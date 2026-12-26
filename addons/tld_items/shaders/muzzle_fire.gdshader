shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A muzzle's fire (tld_muzzle_fire.gd). `star` 0: a tongue along the barrel (UV.y 0 at the mouth,
// 1 at its tip); 1: the burst round the mouth, seen from its end. `seed`: each shot's own shape.
uniform float star = 0.0;
uniform float seed = 0.0;
uniform float power = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.6 + noise(p * 2.3 + 7.0) * 0.28 + noise(p * 5.1 + 3.0) * 0.12; }

void fragment() {
	float d;
	if (star > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float a = atan(p.y, p.x);
		float spikes = pow(abs(cos(a * 2.5 + seed * 6.28)), 5.0) * (0.55 + 0.45 * noise(vec2(a * 2.0, seed * 31.0)));
		float r = length(p) + (fbm(p * 4.0 + seed * 50.0) - 0.5) * 0.3;
		d = clamp(1.0 - r / (0.32 + 0.6 * spikes), 0.0, 1.0);
	} else {
		float v = UV.y;
		float bend = (noise(vec2(v * 3.0, seed * 40.0)) - 0.5) * 0.35 * v;
		float x = abs((UV.x - 0.5) * 2.0 + bend);
		// (swells out of the mouth, then drawn to a ragged point)
		float wide = mix(0.22, 0.8, smoothstep(0.0, 0.3, v)) * pow(1.0 - v, 0.65);
		wide *= 0.65 + 0.7 * fbm(vec2(v * 6.0 - seed * 9.0, seed * 23.0 + UV.x * 3.0));
		d = clamp(1.0 - x / max(wide, 0.001), 0.0, 1.0) * smoothstep(1.0, 0.75, v);
	}
	float hot = pow(d, 0.8);
	vec3 c = mix(vec3(1.0, 0.22, 0.03), vec3(1.0, 0.62, 0.2), smoothstep(0.05, 0.45, hot));
	c = mix(c, vec3(1.0, 0.95, 0.78), smoothstep(0.45, 0.9, hot));
	ALBEDO = c * (0.6 + 3.4 * hot) * power;
	ALPHA = smoothstep(0.0, 0.25, d) * min(power, 1.0);
}
