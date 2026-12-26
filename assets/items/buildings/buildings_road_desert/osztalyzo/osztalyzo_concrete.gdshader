shader_type spatial;
// The OSZTALYZO's concrete (tld_osztalyzo.gd): the worn wall picture in metres (the mesh's own
// box-mapped UVs), its small repeats broken (the user: "the tiny textures repeat a lot") - a
// second sample, larger and turned, blended in patches, large lighter / darker patches over
// the whole - and lighter than before (the user's). Depth by parallax from its height picture.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.66, 0.67, 0.68, 1.0);
uniform float tile_m = 3.0;
uniform float depth = 0.04;
uniform int steps = 16;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return 0.5 * noise(p) + 0.25 * noise(p * 2.03 + 7.1) + 0.125 * noise(p * 4.1 + 3.3) + 0.0625 * noise(p * 8.3 + 1.7);
}

const mat2 TURN = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
const float BIG = 0.43;   // the second sample's scale (larger)

vec2 uv_b(vec2 uv) { return TURN * uv * BIG + vec2(0.31, 0.77); }

float height_at(vec2 uv, float k) {
	return mix(texture(height_tex, uv).r, texture(height_tex, uv_b(uv)).r, k);
}

void fragment() {
	vec2 m = UV;                    // (metres)
	vec2 uv = m / tile_m;
	float k = smoothstep(0.3, 0.7, fbm(m * 0.08));
	// parallax occlusion (as Godot's own: the view in the surface's frame)
	vec3 vd = normalize(normalize(-VERTEX) * mat3(TANGENT, -BINORMAL, NORMAL));
	vec2 dir = vd.xy / max(vd.z, 0.2) * depth;
	float layer = 1.0 / float(steps);
	float d = 0.0;
	vec2 cur = uv;
	float h = height_at(cur, k);
	for (int i = 0; i < steps; i++) {
		if (d >= 1.0 - h) { break; }
		cur -= dir * layer;
		d += layer;
		h = height_at(cur, k);
	}
	uv = cur;
	vec2 ub = uv_b(uv);
	vec3 c = mix(texture(albedo_tex, uv).rgb, texture(albedo_tex, ub).rgb, k);
	// the picture is warm: towards a neutral grey, then lighter or darker in big patches
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(lum), c, 0.35);
	float big = fbm(m * 0.025 + 5.0);
	float stain = smoothstep(0.55, 0.8, fbm(m * 0.05 + 13.0));
	c *= tint.rgb * 1.6 * mix(0.82, 1.1, big) * mix(1.0, 0.8, stain);
	ALBEDO = c;
	vec3 n1 = texture(normal_tex, uv).rgb;
	vec3 n2 = texture(normal_tex, ub).rgb * 2.0 - 1.0;
	n2.xy = transpose(TURN) * n2.xy;
	NORMAL_MAP = mix(n1, n2 * 0.5 + 0.5, k);
	ROUGHNESS = mix(0.88, 0.98, 1.0 - h);
	METALLIC = 0.0;
	AO = mix(0.75, 1.0, h);
	AO_LIGHT_AFFECT = 0.3;
}
