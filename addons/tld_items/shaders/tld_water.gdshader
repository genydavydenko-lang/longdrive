// TLD: creature-forest's lake water (water_sot.gdshader), as it is; its floating-origin offsets
// and wave clock are tld_lakes.gd's.
shader_type spatial;
// cf580: Sea of Thieves-hez hasonló, festett hatású víz (a régi: water.gdshader, world.gd WATER_SOT).
// - hullámzó felszín: 4 egymásra rakott Gerstner-hullám (élesebb taraj, a völgy kerekebb)
// - fénytörés: a víz alatti meder / halak a hullámokkal torzulva látszanak, a mélységgel elnyelődve
//   (a vörös fogy el leghamarabb: sekélyen türkiz, mélyen kék)
// - a vékony hullámhegyen átsüt a nap (türkiz átvilágítás), ha a nap a hullám mögött van
// - a meder sekély részén a fénytörés táncoló fényhálója (kausztika)
// - hab: a part mentén, a partot mosó hullámfrontokon, a hullámtarajokon és a fodrokban
// - Fresnel: lapos szögben az égboltot tükrözi, felülről átlátszik
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

uniform vec3 shallow_tint : source_color = vec3(0.12, 0.52, 0.52);
uniform vec3 deep_color : source_color = vec3(0.015, 0.12, 0.21);
uniform vec3 sss_color : source_color = vec3(0.12, 0.85, 0.66);
uniform vec3 absorb = vec3(0.55, 0.16, 0.11);      // elnyelés m-enként (r, g, b)
uniform float scatter_depth = 3.5;                 // ennyi m-en a víz saját színe teljesen elfedi a medret
uniform float edge_softness = 0.35;
uniform float refract_k = 0.035;
uniform float wave_strength = 0.4;                 // a normáltérképes apró fodrozás
uniform float wave_scale = 1.0;                    // a hullámok magassága (1: tavi szél)
uniform float sss_k = 1.3;
uniform float sun_glint = 1.0;
uniform float glint_aa = 1.0;   // cf663: 1 = szelídebb, korlátozott csillanás (nincs villogó fehér pont); 0 = a régi
// cf743: specular élsimítás (1 = be, 0 = a régi): ahol a normál képpontról képpontra erősen változik
// (apró fodrok, távolban, mozgás közben), ott a felület érdesebbnek számít, így az ég tükörképében a
// nap / hold korongja és a nap csillanása nem esik szét képpontnyi, villogó fehér pontokra.
uniform float spec_aa = 1.0;
uniform float spec_aa_amount = 1.0;   // a normál-változás súlya (a Godot beépítettje 0,25)
uniform float spec_aa_limit = 0.25;   // a hozzáadott érdesség² felső korlátja
// cf775: messze egyszerűbb víz: a hullám (160 m-en túl úgyis lapos), a gyűrűzés (~90 m-en túl), a második mélység-
// minta és a hab (~215 m-en túl úgyis nulla) kimarad. A látvány ugyanaz, csak kevesebb számolás. 0 = a régi.
uniform float far_lite = 1.0;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

// a lebegő origó miatti eltolás (tört rész, a world.gd számolja): xy a nagy, zw a kis hullám
uniform vec4 water_uv_off = vec4(0.0);   // (TLD: set by tld_lakes.gd, not a global)
// hullámonkénti fáziseltolás a lebegő origó miatt (world.gd _wave_phases)
uniform vec4 wave_ph = vec4(0.0);
// a hullámok ideje (a world.gd lépteti; ugyanezzel számolja a felszín magasságát a kameránál)
uniform float wave_time = 0.0;
// fodrok: (x, z, kezdőidő, erősség) — a world.gd tölti a vízben járók nyomán
uniform vec4 ripples[12];
// cf883: a kutak aknájában nincs tengerszinti vízsík (ott a kút saját vize van): (x, z, sugár, -)
uniform vec4 holes[8];
// cf902: a hab erőssége (a kút vizén 0: nincs fehér hab a szélén, a fodrozás marad)
uniform float foam_k = 1.0;
uniform float ripple_clock = 0.0;

// cf585: a parti hullámok közös órája a terep shaderével (shore_swash.gdshaderinc), és a parton
// csillapodó hullámzás (a csúcsszín R: a meder mélysége, world_gen._water_shore_colors)
#define SHORE_SWASH
uniform vec2 terrain_noise_off = vec2(0.0);   // (TLD: tld_lakes.gd)
#include "res://addons/alapok_terrain/shaders/shore_swash.gdshaderinc"

varying vec3 world_pos;
varying float v_crest;     // 0..1: mennyire van a hullám tetején
varying float v_far;
varying float v_spec_k;    // cf743: a specular élsimítás hozzáadott érdesség²-e (a fragment számolja, a light() használja)

// a hullámok: irány (normalizált), hullámhossz (m), amplitúdó (m), élesség (Q)
const vec2 D0 = vec2(0.8, 0.6);
const vec2 D1 = vec2(-0.4472, 0.8944);
const vec2 D2 = vec2(0.9535, -0.3015);
const vec2 D3 = vec2(-0.7071, -0.7071);
const vec4 LAMBDA = vec4(9.0, 6.5, 4.2, 2.8);
const vec4 AMP = vec4(0.075, 0.05, 0.03, 0.018);
const vec4 STEEP = vec4(0.55, 0.5, 0.45, 0.4);

void gerstner(vec2 p, float t, float amp_k, out vec3 disp, out vec3 nrm) {
	disp = vec3(0.0);
	vec3 tx = vec3(1.0, 0.0, 0.0);
	vec3 tz = vec3(0.0, 0.0, 1.0);
	vec2 dirs[4] = vec2[](D0, D1, D2, D3);
	for (int i = 0; i < 4; i++) {
		float k = 6.2831853 / LAMBDA[i];
		float w = sqrt(9.8 * k);
		float a = AMP[i] * amp_k;
		vec2 d = dirs[i];
		float f = k * dot(d, p) - w * t + wave_ph[i];
		float q = STEEP[i] / (k * max(AMP[i], 0.0001) * 4.0);
		float c = cos(f);
		float s = sin(f);
		disp.x += q * a * d.x * c;
		disp.z += q * a * d.y * c;
		disp.y += a * s;
		// a felszín érintői (a normálhoz)
		float wa = k * a;
		tx += vec3(-q * d.x * d.x * wa * s, d.x * wa * c, -q * d.x * d.y * wa * s);
		tz += vec3(-q * d.x * d.y * wa * s, d.y * wa * c, -q * d.y * d.y * wa * s);
	}
	nrm = normalize(cross(tz, tx));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dcam = length(world_pos - CAMERA_POSITION_WORLD);
	v_far = smoothstep(25.0, 220.0, dcam);
	float fade = 1.0 - smoothstep(40.0, 160.0, dcam);
	vec3 disp;
	vec3 nrm;
	float shore_k = 1.0;
#ifdef SHORE_SWASH
	// sekélyen a hullám ellaposodik (a part közelében alig mozog a vízsík)
	shore_k = mix(0.15, 1.0, smoothstep(0.0, 1.0, COLOR.r));
#endif
	if (far_lite > 0.5 && fade <= 0.0) {
		disp = vec3(0.0);
		nrm = vec3(0.0, 1.0, 0.0);
	} else {
		gerstner(world_pos.xz, wave_time, wave_scale * fade * shore_k, disp, nrm);
	}
	VERTEX += disp;
	world_pos += disp;
	NORMAL = nrm;
	float amax = (AMP.x + AMP.y + AMP.z + AMP.w) * max(wave_scale, 0.001);
	v_crest = clamp(disp.y / amax * 0.5 + 0.5, 0.0, 1.0) * fade;
}

vec3 ripple_field(vec2 p) {
	vec2 g = vec2(0.0);
	float ring_glow = 0.0;
	for (int i = 0; i < 12; i++) {
		vec4 r = ripples[i];
		if (r.w <= 0.0) { continue; }
		float age = ripple_clock - r.z;
		if (age < 0.0 || age > 6.0) { continue; }
		vec2 d = p - r.xy;
		float dist = length(d) + 0.0001;
		float front = age * 0.75;
		float x = dist - front;
		float env = exp(-x * x * 9.0) * r.w * (1.0 - age / 6.0) / (1.0 + front * 1.5);
		float wave = cos(x * 26.0) * env;
		g += d / dist * wave * 0.9;
		ring_glow += max(sin(x * 26.0), 0.0) * env;
	}
	return vec3(g, ring_glow);
}

// (a kompatibilis renderer mélysége 0..1 helyett -1..1 NDC-ben értendő)
float ndc_z(float d) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return d * 2.0 - 1.0;
#else
	return d;
#endif
}

float scene_depth_at(vec2 suv, mat4 inv_proj) {
	float depth_raw = ndc_z(texture(depth_texture, suv).r);
	vec4 sv = inv_proj * vec4(suv * 2.0 - 1.0, depth_raw, 1.0);
	return sv.z / sv.w;
}

void fragment() {
	for (int hi = 0; hi < 8; hi++) {
		if (holes[hi].z > 0.0 && distance(world_pos.xz, holes[hi].xy) < holes[hi].z) {
			discard;
		}
	}
	float far = v_far;
	vec2 uv1 = world_pos.xz * 0.045 + water_uv_off.xy + TIME * vec2(0.012, 0.008);
	vec2 uv2 = world_pos.xz * 0.11 + water_uv_off.zw + TIME * vec2(-0.010, 0.016);
	NORMAL_MAP = mix(texture(normal_a, uv1).rgb, texture(normal_b, uv2).rgb, 0.5);
	vec3 rf = vec3(0.0);
	if (far_lite < 0.5 || far < 0.3) {
		rf = ripple_field(world_pos.xz);
	}
	NORMAL_MAP.xy = clamp(NORMAL_MAP.xy - rf.xy * 0.8, 0.0, 1.0);
	NORMAL_MAP_DEPTH = wave_strength * (1.0 - 0.85 * far);

	// a víz vastagsága a felszín mögött (nézeti irányban)
	float scene_z = scene_depth_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_depth = clamp(VERTEX.z - scene_z, 0.0, 200.0);
	// fénytörés: a víz alatti kép a felszín dőlésével eltolva (de csak ha az eltolt pont is víz alatt van)
	vec2 nofs = (NORMAL_MAP.xy - 0.5) * 2.0 * NORMAL_MAP_DEPTH + (NORMAL.xz - vec2(0.0)) * 0.6;
	vec2 ruv = SCREEN_UV + nofs * refract_k * clamp(water_depth, 0.0, 1.5) * (1.0 - far);
	float rz = scene_z;
	if (far_lite < 0.5 || far < 0.995) {
		rz = scene_depth_at(ruv, INV_PROJECTION_MATRIX);
	} else {
		ruv = SCREEN_UV;
	}
	if (rz > VERTEX.z) {
		ruv = SCREEN_UV;
		rz = scene_z;
	}
	float depth_r = clamp(VERTEX.z - rz, 0.0, 200.0);
	vec3 bottom = texture(screen_texture, ruv).rgb;

	// (a meder fényhálóját a terep shadere rajzolja: water_caustics.gdshaderinc, víz alól is látszik)

	// elnyelés (Beer-Lambert): a vörös fogy el leghamarabb; a víz saját színe a mélységgel nő
	vec3 trans = exp(-absorb * depth_r);
	float scat = 1.0 - exp(-depth_r / scatter_depth);
	vec3 body = mix(shallow_tint, deep_color, smoothstep(0.0, 1.0, scat));

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	// hab
	float foam = 0.0;
	if (far_lite < 0.5 || far < 0.995 || v_crest > 0.001) {
	float fn = texture(normal_b, world_pos.xz * 0.35 + water_uv_off.zw * 3.0 + TIME * vec2(0.03, -0.02)).r;
	float fn2 = texture(normal_a, world_pos.xz * 0.6 - water_uv_off.xy * 5.0 - TIME * vec2(0.02, 0.035)).g;
	float shore = 1.0 - smoothstep(0.0, 0.3 + 0.12 * sin(TIME * 0.9 + world_pos.x * 0.3), water_depth)   /* (TLD: a narrower foam: its shores are flatter) */;
	foam = smoothstep(0.5, 0.75, (fn + fn2) * 0.5 + shore * 0.55) * shore * (1.0 - far);
	float wash_n = fn * 0.6 + fn2 * 0.4;
	float wash = 0.0;
	for (int k = 0; k < 2; k++) {
#ifdef SHORE_SWASH
		// lassabb, a terep kifutó hullámával egy ütemben (a front a parthoz érve fut ki a homokra)
		vec2 pa = world_pos.xz + terrain_noise_off / 0.045;
		float ph = fract((TIME * SWASH_RATE + swash_offset(pa)) * 0.5 + float(k) * 0.5 + (wash_n - 0.5) * 0.08);
#else
		float ph = fract(TIME * 0.16 + float(k) * 0.5 + wash_n * 0.35 + sin(world_pos.x * 0.07 + world_pos.z * 0.05) * 0.2);
#endif
		float front = (1.0 - ph) * 0.8;
		float line = 1.0 - smoothstep(0.0, 0.04 + 0.07 * ph, abs(water_depth - front));
		wash += line * smoothstep(0.0, 0.25, ph) * (1.0 - smoothstep(0.75, 1.0, ph));
	}
	wash *= smoothstep(0.35, 0.65, wash_n + 0.25) * (1.0 - far);
	// a hullámtarajon foszladozó hab
	// (TLD: the crest worked out here, not between the mesh's points: it made white diamonds)
	float ch = 0.0;
	vec2 cd[4] = vec2[](D0, D1, D2, D3);
	for (int i = 0; i < 4; i++) {
		float ck = 6.2831853 / LAMBDA[i];
		ch += AMP[i] * sin(ck * dot(cd[i], world_pos.xz) - sqrt(9.8 * ck) * wave_time + wave_ph[i]);
	}
	float cr = v_crest > 0.55 ? ch / (AMP.x + AMP.y + AMP.z + AMP.w) * 0.5 + 0.5 : 0.0;
	float fn3 = texture(normal_b, world_pos.xz * 1.3 + TIME * vec2(-0.03, 0.02)).r;
	float crest = smoothstep(0.8, 1.0, cr + (wash_n - 0.5) * 0.35) * smoothstep(0.5, 0.68, fn3 * 0.6 + fn2 * 0.4) * (1.0 - far);
	foam = clamp(max(max(foam, wash * 0.8), crest * 0.4) + rf.z * 0.35, 0.0, 1.0);
	}
	foam *= foam_k;

	if (FRONT_FACING) {
		// a megtört meder (már megvilágított kép) áttűnik, a víz saját színe szórt fényként
		EMISSION = bottom * trans * (1.0 - scat) * (1.0 - foam) * (1.0 - fres * 0.85);
		ALBEDO = mix(body * scat, vec3(0.9, 0.93, 0.92), foam);
		ALPHA = clamp(water_depth / edge_softness, 0.0, 1.0);
		ALPHA = max(ALPHA, foam * 0.8 * clamp(water_depth / 0.05, 0.0, 1.0));
	} else {
		// alulról (víz alatt): sötétebb, a felszín fénye halványan átszűrődik
		EMISSION = texture(screen_texture, SCREEN_UV).rgb * vec3(0.35, 0.6, 0.6);
		ALBEDO = deep_color;
		ALPHA = 0.85;
	}
	ROUGHNESS = mix(mix(0.04, 0.35, far), 0.8, foam);
	v_spec_k = 0.0;
	if (spec_aa > 0.5) {
		// a hullám-normál és a normáltérkép dőlésének képtérbeli változása (Kaplanyan-féle szűrés)
		vec2 nm = (NORMAL_MAP.xy * 2.0 - 1.0) * NORMAL_MAP_DEPTH;
		vec3 dnx = dFdx(NORMAL);
		vec3 dny = dFdy(NORMAL);
		vec2 dmx = dFdx(nm);
		vec2 dmy = dFdy(nm);
		float nvar = dot(dnx, dnx) + dot(dny, dny) + dot(dmx, dmx) + dot(dmy, dmy);
		v_spec_k = min(2.0 * spec_aa_amount * nvar, spec_aa_limit);
		ROUGHNESS = sqrt(min(1.0, ROUGHNESS * ROUGHNESS + v_spec_k));
	}
	METALLIC = 0.0;
	SPECULAR = mix(0.55, 0.3, far) * (1.0 - foam);
}

void light() {
	// szórt fény (a hab és a víz saját színe)
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / 3.14159;
	// a hullámhegyen átsütő nap: ha a nap a hullám mögött van (a néző felé süt át rajta)
	float back = pow(clamp(dot(VIEW, -LIGHT) * 0.6 + 0.4, 0.0, 1.0), 4.0);
	float thin = mix(0.25, 1.0, v_crest) * (1.0 - v_far);
	float side = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	SPECULAR_LIGHT += sss_color * back * thin * (0.35 + side) * sss_k * ATTENUATION * LIGHT_COLOR * 0.25;
	// a nap csillogása (messze tompítva, különben vibráló fénypontok)
	vec3 h = normalize(LIGHT + VIEW);
	// cf663 (glint_aa): a túl éles (900-as kitevőjű) csillanás képpontnyi, villogó fehér pontokat
	// adott (főleg mozgás közben, a fáklyák / tűz fényénél is); szélesebb, korlátozott csillanás
	float ex = mix(mix(900.0, 120.0, v_far), mix(240.0, 80.0, v_far), glint_aa);
	float spec_e = 1.0;
	if (spec_aa > 0.5) {
		// cf743: a csillanás is kiszélesedik (a Blinn-kitevő érdesség²-ként: 2 / (ex + 2)), a csúcsa
		// ugyanannyival halványabb (az összfény nagyjából marad)
		float a2 = 2.0 / (ex + 2.0);
		float a2w = a2 + v_spec_k;
		ex = max(2.0 / a2w - 2.0, 4.0);
		spec_e = a2 / a2w;
	}
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), ex) * spec_e;
	float f0 = 0.02 + 0.98 * pow(1.0 - clamp(dot(h, VIEW), 0.0, 1.0), 5.0);
	vec3 gl = spec * (0.6 + f0 * 6.0) * sun_glint * (1.0 - 0.8 * v_far) * ATTENUATION * LIGHT_COLOR;
	if (glint_aa > 0.5) {
		gl = min(gl * 0.8, vec3(1.6));
	}
	SPECULAR_LIGHT += gl;
}
