shader_type spatial;
// The big petrol station's asphalt (the user: parallax, PBR, all that makes it nice).
// Mapped from above in metres (the building's own frame: it doesn't slide with the floating
// origin), parallax occlusion from the texture's brightness (the grain and the cracks sunk in),
// the tiling broken (a second, turned and scaled sample blended in patches), large patches
// lighter / darker, sand dust in places, roughness from the grain.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 2.5;            // m one tile covers
uniform float depth = 0.035;           // parallax depth (tiles)
uniform int steps = 14;
uniform vec4 tint : source_color = vec4(0.92, 0.9, 0.88, 1.0);
uniform vec4 dust : source_color = vec4(0.72, 0.6, 0.43, 1.0);
uniform float dust_amount = 0.2;
uniform float normal_strength = 1.2;

varying vec3 v_pos;     // from the object's origin, world-turned (m)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return 0.5 * noise(p) + 0.25 * noise(p * 2.03 + 7.1) + 0.125 * noise(p * 4.1 + 3.3);
}

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// the height (0 low .. 1 high): the albedo's brightness, both samples by the patches
float height(vec2 uv, float k) {
	float a = dot(textureLod(albedo_tex, uv, 2.0).rgb, vec3(0.33));
	float b = dot(textureLod(albedo_tex, TURN * uv * 0.73 + 0.37, 2.0).rgb, vec3(0.33));
	return mix(a, b, k);
}

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec2 uv = v_pos.xz / tile_m;
	float k = smoothstep(0.35, 0.65, fbm(v_pos.xz * 0.09));   // which sample, in patches
	// parallax occlusion: along the view, down into the grain
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 dir = -vw.xz / max(vw.y, 0.25) * depth;
	float layer = 1.0 / float(steps);
	float d = 0.0;
	vec2 cur = uv;
	float h = height(cur, k);
	for (int i = 0; i < steps; i++) {
		if (d >= 1.0 - h) { break; }
		cur += dir * layer;
		d += layer;
		h = height(cur, k);
	}
	uv = cur;
	vec2 uv2 = TURN * uv * 0.73 + 0.37;
	vec3 c = mix(texture(albedo_tex, uv).rgb, texture(albedo_tex, uv2).rgb, k);
	vec3 n1 = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	vec3 n2 = texture(normal_tex, uv2).rgb * 2.0 - 1.0;
	n2.xy = transpose(TURN) * n2.xy;
	vec3 nt = normalize(mix(n1, n2, k));
	nt.xy *= normal_strength;
	nt.xy = clamp(nt.xy, vec2(-1.0), vec2(1.0));
	// large patches: lighter, darker, sand dust (more in the low parts)
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.3);   // (the picture is brown: asphalt grey)
	float big = fbm(v_pos.xz * 0.035 + 11.0);
	c *= tint.rgb * mix(0.82, 1.12, big);
	float sand = smoothstep(0.55, 0.85, fbm(v_pos.xz * 0.06 + 3.0)) * dust_amount;
	sand = clamp(sand + (1.0 - h) * 0.15 * dust_amount, 0.0, 1.0);
	c = mix(c, dust.rgb * mix(0.85, 1.05, noise(v_pos.xz * 3.0)), sand);
	ALBEDO = c;
	ROUGHNESS = clamp(mix(0.78, 0.96, 1.0 - h) + sand * 0.05, 0.0, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.4;
	AO = mix(0.7, 1.0, h);
	AO_LIGHT_AFFECT = 0.3;
	// the normal: the picture's, along the world's x / z (the mapping's) on the surface
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	NORMAL_MAP = vec3(nt.xy * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 0.4, sand);
}
