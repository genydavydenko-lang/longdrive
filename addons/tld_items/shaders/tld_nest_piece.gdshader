shader_type spatial;
render_mode cull_disabled;
// A piece of a broken hornets' nest (tld_wasp_nest.gd): its paper outside, darker inside and at
// its torn edges (COLOR.r: 1 outside .. 0 inside); `gone` 0..1: it crumbles to dust.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
varying vec3 at;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 inside = c * vec3(0.5, 0.44, 0.38) * (0.75 + 0.5 * noise(at * 60.0));
	ALBEDO = mix(inside, c, COLOR.r);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = COLOR.r;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	if (gone > 0.0) {
		float n = noise(at * 22.0) * 0.55 + noise(at * 90.0) * 0.45;
		float left = n - (gone * 1.1 - 0.05);
		if (left < 0.0) {
			discard;
		}
		ALBEDO *= mix(0.45, 1.0, smoothstep(0.0, 0.12, left));   // (its edges dark as they go)
	}
}
