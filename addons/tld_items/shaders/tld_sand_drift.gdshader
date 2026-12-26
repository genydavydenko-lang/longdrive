shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// The sand blown onto something that isn't the terrain (a tunnel mouth's block: tld_road.gd
// _drift): coloured exactly as the ground's sand is by alapok_terrain's terrain.gdshaderinc -
// the sand's texture x its tint (tld_sand_look.gd: the owner's sliders), the desert's large
// patches of colour, the soft light and dark stretches, the grains up close. Its functions
// and numbers below are that shader's: change them together.
// UV: the real world place (x / z, m), UV2: the same, periodic every 4096 m (fine detail).

uniform sampler2DArray tex_a : filter_linear_mipmap_anisotropic, repeat_enable;   // (the terrain's own arrays)
uniform sampler2DArray tex_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer = 0.0;   // (the sand's place in them)
uniform sampler2D noise_tab : filter_linear, repeat_enable;
uniform vec4 look = vec4(1.0, 1.0, 1.0, 0.95);    // the layer's tint (linear), least roughness
uniform vec4 info = vec4(3.0, 1.0, 0.0, 1.0);     // m per tile, relief, -, shades
uniform float ground_specular = 0.3;
uniform float detail_strength = 1.0;
uniform float far_detail = 1.0;
varying vec3 v_nrm;

float tn(vec2 p, int k) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(float((k * 37 + 11) & 255), float((k * 91 + 47) & 255));
	return texture(noise_tab, (mod(i + o, 256.0) + f + 0.5) / 256.0).r;
}

#include "res://addons/alapok_terrain/shaders/rain_soak.gdshaderinc"

uint hash_u(ivec2 c) {
	uint h = uint(c.x) * 0x8da6b343u ^ uint(c.y) * 0xd8163841u;
	h ^= h >> 13u;
	h *= 0x5bd1e995u;
	h ^= h >> 15u;
	return h;
}

float dt_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(40000, 40000));
	q = q * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n) * (1.0 / 4294967295.0);
}

float dt_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(dt_hash(i), dt_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(dt_hash(i + vec2(0.0, 1.0)), dt_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 desert_shades(vec2 pa, float k) {
	vec2 q = mat2(vec2(0.83, -0.56), vec2(0.56, 0.83)) * pa + vec2(5123.0, -2711.0);
	q += vec2(dt_noise(q / 120.0 + vec2(1.3, 7.7)), dt_noise(q / 120.0 + vec2(9.1, 2.4))) * 70.0 - 35.0;
	float n1 = dt_noise(q / 260.0) * 0.6 + dt_noise(q / 95.0) * 0.28 + dt_noise(q / 33.0) * 0.12;
	float n2 = dt_noise(q / 180.0 + vec2(17.3, 4.1)) * 0.7 + dt_noise(q / 61.0 + vec2(3.7, 9.2)) * 0.3;
	float n3 = dt_noise(q / 140.0 + vec2(-8.1, 21.7)) * 0.75 + dt_noise(q / 47.0 - vec2(5.5, 1.3)) * 0.25;
	vec3 cream = vec3(1.10, 1.06, 0.98);
	vec3 ochre = vec3(1.05, 0.89, 0.66);
	vec3 red = vec3(1.00, 0.77, 0.59);
	vec3 umber = vec3(0.80, 0.70, 0.56);
	vec3 t = mix(cream, ochre, smoothstep(0.3, 0.72, n1));
	t = mix(t, red, smoothstep(0.55, 0.82, n2) * 0.85);
	t = mix(t, umber, smoothstep(0.62, 0.85, n3) * 0.6);
	t *= 0.96 + 0.08 * dt_noise(q / 7.0 + vec2(4.2, 1.9));
	return mix(vec3(1.0), t, k);
}

vec3 albedo_of(vec4 a) {
	vec3 c = a.rgb;
	return c * c * (c * 0.305306 + 0.682171) + c * 0.012522;
}

void vertex() {
	v_nrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 wp = UV;
	vec2 wd = UV2;
	vec3 nw = normalize(v_nrm);
	float dist = length(VERTEX);
	vec2 gdx = dFdx(wd);
	vec2 gdy = dFdy(wd);
	// two sizes by distance, as the ground's
	float lv = far_detail > 0.0 ? clamp(log2(max(dist, 1.0) / 75.0) / 3.0, 0.0, 2.999) : 0.0;
	float band = floor(lv);
	float sa = info.x * pow(8.0, band);
	float sb = sa * 8.0;
	float wb = lv - band;
	vec3 ua = vec3(wd / sa, layer);
	vec3 ub = vec3(wd / sb, layer);
	vec3 alb = mix(albedo_of(textureGrad(tex_a, ua, gdx / sa, gdy / sa)), albedo_of(textureGrad(tex_a, ub, gdx / sb, gdy / sb)), wb);
	vec4 b = mix(textureGrad(tex_b, ua, gdx / sa, gdy / sa), textureGrad(tex_b, ub, gdx / sb, gdy / sb), wb);
	vec2 nt = (b.ag * 2.0 - 1.0) * info.y;
	float rough = b.r;
	vec3 n_final = normalize(vec3(nw.x + nt.x, nw.y, nw.z - nt.y));
	alb *= look.rgb;
	if (info.w > 0.0) {
		alb *= desert_shades(wp, info.w);
	}
	alb *= 0.85 + 0.3 * (tn(wp / 60.0, 92) * 0.4 + tn(wp / 400.0, 93) * 0.6);
	alb *= mix(vec3(1.0), mix(vec3(0.9, 1.0, 0.88), vec3(1.1, 0.97, 1.06), tn(wp / 1700.0, 94)), far_detail);
	// the grains up close
	float fp = length(gdx) + length(gdy);
	float g_fine = (1.0 - smoothstep(0.003, 0.012, fp)) * detail_strength;
	float g_mid = (1.0 - smoothstep(0.015, 0.07, fp)) * detail_strength;
	if (g_mid > 0.0) {
		float h1 = float(hash_u(ivec2(floor(wd * 240.0))) & 1023u) / 1023.0;
		float m1 = tn(wd * 45.0, 97);
		float m2 = tn(wd * 11.0, 98);
		float gr = (h1 - 0.5) * 0.12 * g_fine + ((m1 - 0.5) * 0.07 + (m2 - 0.5) * 0.06) * g_mid;
		gr += (step(0.98, h1) * 0.3 - step(h1, 0.015) * 0.15) * g_fine;
		alb *= 1.0 + gr;
		vec2 bump = vec2(tn(wd * 45.0 + 3.7, 99) - 0.5, tn(wd * 45.0 - 5.1, 100) - 0.5) * 0.14 * g_mid
				+ vec2(h1 - 0.5, fract(h1 * 7.31) - 0.5) * 0.12 * g_fine;
		n_final = normalize(n_final + vec3(bump.x, 0.0, bump.y));
	}
	rough = max(rough, look.w);
	float spec = ground_specular;
	rain_soak(wp, nw.y, alb, rough, spec);
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_final, 0.0)).xyz);
}
