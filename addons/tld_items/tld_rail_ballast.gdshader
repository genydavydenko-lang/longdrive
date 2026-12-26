// The railway's ballast bed (tld_rail.gd): the start house's gravel road's brown gravel
// (tld_gravel_road.gdshader's look, without its ruts), laid by world x z; its foot ragged into the
// sand. UV.x: 0 .. 1 across, UV.y: m along.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.25, 0.98, 0.72);
uniform float tile = 3.0;

varying vec3 wp;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz / tile;
	vec3 a = texture(albedo_tex, uv).rgb;
	float n = vn(wp.xz * 0.9) * 0.6 + vn(wp.xz * 5.0) * 0.4;
	// its foot: ragged, under the sand
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;           // 0 at its feet, 1 in its middle
	float keep = edge * 4.0 + (n - 0.5) * 1.2;
	if (keep < 0.3) {
		discard;
	}
	float blot = vn(wp.xz * 0.15);
	float l = dot(a, vec3(0.3, 0.55, 0.15));
	vec3 brown = vec3(0.7, 0.5, 0.31) * (0.6 + 1.0 * l);
	vec3 col = mix(a * tint, brown, 0.85) * (0.85 + 0.3 * blot);
	vec3 sand = vec3(0.78, 0.64, 0.45);
	col = mix(col, sand, smoothstep(0.9, 0.4, keep) * 0.6);
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.8 + 0.1 * (blot - 0.5);
	SPECULAR = 0.4;
}
