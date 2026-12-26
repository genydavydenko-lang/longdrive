// TLD: creature-forest's stone (rock.gdshader) for the lakes, without its cracks (tld_lake_life.gd).
shader_type spatial;
// Szikla / kő: göröngyös, de sima felületű alak (csúcsponteltolás, a normálisok az eltolt
// felületből számolva), kőszerű foltos-szemcsés felület parallaxszal (a mélyedések, erek és a
// repedések a nézés szögétől függően "beljebb" látszanak), és a sérüléssel terjedő, bevájt
// repedések. Minden a kő saját terében számolódik, így a mozgó (gördülő) köveken is jó.
// MultiMesh-ben a példány egyedi adata (INSTANCE_CUSTOM): r = sérülés (0..1), g = alak-mag.
// Különálló kőnél a "seed" és "damage" uniform számít.
render_mode diffuse_burley, specular_schlick_ggx;

uniform bool use_instance_custom = true;
uniform float seed = 0.0;
uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float bumpiness = 0.2;
uniform vec3 tint : source_color = vec3(1.0);
uniform float parallax_depth = 0.035;   // a felületi mélyedések mélysége (m)
uniform float crack_depth = 0.06;       // a repedések mélysége (m)
// súrlódó nézési szögnél a parallax elhalványul (különben hosszú, sötét csíkokká nyúlnak a
// mélyedések a kő peremén); false: a régi viselkedés
uniform bool grazing_fade = true;
// moha (world.gd WATER_LIFE: a víz alatti és a parti kövek): a felfelé néző részeken, foltokban
uniform float moss = 0.0;
uniform vec3 moss_color : source_color = vec3(0.2, 0.32, 0.1);
// nedves kő (a parton): sötétebb, fényesebb
uniform float wet = 0.0;

varying vec3 obj_p;      // objektumtérbeli pont, méterben (a példány skálájával)
varying vec3 obj_n;      // objektumtérbeli normális (méretezett tér)
varying vec3 obj_sc;
varying float v_seed;
varying float v_damage;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash13(i);
	float b = hash13(i + vec3(1, 0, 0));
	float c = hash13(i + vec3(0, 1, 0));
	float d = hash13(i + vec3(1, 1, 0));
	float e = hash13(i + vec3(0, 0, 1));
	float g = hash13(i + vec3(1, 0, 1));
	float h = hash13(i + vec3(0, 1, 1));
	float k = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// az alak: a gömbfelszín kifelé tolása az irány szerint
float shape_disp(vec3 dir, float sd) {
	float n = fbm(dir * 1.6 + sd) * 2.0 - 1.0;
	float n2 = vnoise(dir * 4.0 + sd * 1.3) * 2.0 - 1.0;
	return n * bumpiness + n2 * bumpiness * 0.35;
}

void vertex() {
	v_seed = use_instance_custom ? INSTANCE_CUSTOM.g * 9.0 : seed;
	v_damage = use_instance_custom ? INSTANCE_CUSTOM.r : damage;
	float r = length(VERTEX);
	vec3 dir = VERTEX / max(r, 0.0001);
	// az eltolt felület és két szomszédos pontja: ebből a sima (nem szögletes) normális
	vec3 t1 = normalize(cross(dir, abs(dir.y) < 0.95 ? vec3(0, 1, 0) : vec3(1, 0, 0)));
	vec3 t2 = cross(dir, t1);
	float e = 0.04;
	vec3 d1 = normalize(dir + t1 * e);
	vec3 d2 = normalize(dir + t2 * e);
	vec3 p0 = VERTEX * (1.0 + shape_disp(dir, v_seed));
	vec3 base1 = d1 * r;
	vec3 base2 = d2 * r;
	vec3 p1 = base1 * (1.0 + shape_disp(d1, v_seed));
	vec3 p2 = base2 * (1.0 + shape_disp(d2, v_seed));
	vec3 nn = normalize(cross(p1 - p0, p2 - p0));
	if (dot(nn, dir) < 0.0) {
		nn = -nn;
	}
	VERTEX = p0;
	NORMAL = nn;
	obj_sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	obj_p = VERTEX * obj_sc + vec3(v_seed * 3.1);
	obj_n = normalize(nn / obj_sc);
}

float surf_depth(vec3 p) {
	// gödröcskék, erek: a fbm völgyei mélyebbek
	return 1.0 - fbm3(p * 5.0 + 3.0);
}

void fragment() {
	// nézési irány a kő terében (a kamerától a pont felé)
	vec3 view_w = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	mat3 rot = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	vec3 view_o = normalize(transpose(rot) * view_w);
	vec3 n = normalize(obj_n);
	// parallax: a nézés irányában "befelé" lépkedünk, amíg a sugár a felület alá nem ér
	float ndv_raw = dot(-view_o, n);
	float ndv = max(ndv_raw, grazing_fade ? 0.35 : 0.15);
	float pdepth = parallax_depth * (grazing_fade ? smoothstep(0.08, 0.45, ndv_raw) : 1.0) * (1.0 - smoothstep(6.0, 12.0, length(VERTEX)));
	const int STEPS = 5;
	float ls = max(pdepth, 0.00001) / float(STEPS);
	vec3 stepv = view_o / ndv * ls;
	vec3 p = obj_p;
	float depth = 0.0;
	float prev_gap = surf_depth(p) * pdepth;   // > 0: még a felület fölött
	for (int i = 0; i < STEPS && pdepth > 0.0005; i++) {
		vec3 pn = p + stepv;
		float dn = depth + ls;
		float gap = surf_depth(pn) * pdepth - dn;
		if (gap <= 0.0) {
			// a két lépés között lineárisan pontosítjuk a metszéspontot (nincs lépcsőzés)
			float t = prev_gap / max(prev_gap - gap, 0.00001);
			p = mix(p, pn, clamp(t, 0.0, 1.0));
			break;
		}
		p = pn;
		depth = dn;
		prev_gap = gap;
	}
	// domborzat-normális a mélység gradienséből (a kő terében)
	float e = 0.01;
	float h0 = surf_depth(p);
	vec3 g = vec3(surf_depth(p + vec3(e, 0, 0)) - h0, surf_depth(p + vec3(0, e, 0)) - h0, surf_depth(p + vec3(0, 0, e)) - h0) / e;
	g -= n * dot(g, n);
	vec3 nb = normalize(n + g * 0.03);
	NORMAL = normalize((VIEW_MATRIX * vec4(rot * nb, 0.0)).xyz);

	// alapszín: a példány színe (COLOR) foltokkal, erezettel és apró szemcsékkel
	float big = fbm(p * 1.3);
	float mid = fbm3(p * 4.5 + 5.0);
	float grain = hash13(floor(p * 70.0));
	float vein = smoothstep(0.035, 0.0, abs(fbm3(p * 2.2 + 11.0) - 0.5));
	vec3 srgb = COLOR.rgb;
	vec3 base = mix(srgb / 12.92, pow((srgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, srgb)) * tint;
	vec3 col = base * (0.72 + big * 0.45) * (0.88 + mid * 0.24);
	col *= 0.92 + grain * 0.16;
	col = mix(col, col * 1.25 + vec3(0.03), vein * 0.5);
	float lichen = smoothstep(0.62, 0.72, fbm3(p * 3.0 + 23.0));
	col = mix(col, col * vec3(0.78, 0.8, 0.7), lichen * 0.5);
	// a mélyedések sötétebbek (önárnyék)
	col *= mix(1.0, 0.7, smoothstep(0.45, 0.85, h0));
	float mk = 0.0;
	if (moss > 0.0) {
		float up = clamp((rot * nb).y * 1.4 - 0.1, 0.0, 1.0);
		float mn = fbm(p * 2.4 + 7.0);
		mk = clamp(up * smoothstep(0.35, 0.65, mn + up * 0.25) * moss, 0.0, 1.0);
		vec3 mc = moss_color * (0.75 + 0.5 * fbm3(p * 9.0));
		col = mix(col, mc, mk);
	}
	if (wet > 0.0) {
		col *= 1.0 - 0.35 * wet;
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.97, mk) - wet * 0.45 * (1.0 - mk);
	SPECULAR = 0.25 + wet * 0.2;
}
