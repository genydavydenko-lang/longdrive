// A ratbug's coat (tld_ratbug.gd): its colour in shades, patches of a second colour, small
// spots on its back, a lighter belly. The pattern sits on the skin: COLOR holds each vertex's
// place on the model at rest (made so in assets/creatures/ratbug), so it moves with it.
shader_type spatial;
render_mode cull_back;

uniform vec3 base_col : source_color = vec3(0.4, 0.27, 0.17);
uniform vec3 patch_col : source_color = vec3(0.85, 0.83, 0.8);
uniform vec3 spot_col : source_color = vec3(0.08, 0.07, 0.06);
uniform float patches = 0.35;      // how much of it the second colour covers (0: none)
uniform float spots = 0.5;         // how many spots on its back (0: none)
uniform vec3 seed = vec3(0.0);

varying vec3 rest;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03) * 0.3 + vnoise(p * 4.1) * 0.15;
}

// the nearest of a grid of points, each nudged about: a small round spot where it is near
float spot(vec3 p) {
	vec3 i = floor(p);
	float best = 9.0;
	for (int x = -1; x <= 1; x++)
	for (int y = -1; y <= 1; y++)
	for (int z = -1; z <= 1; z++) {
		vec3 c = i + vec3(float(x), float(y), float(z));
		vec3 o = vec3(h3(c), h3(c + 31.7), h3(c + 57.1));
		float r = 0.18 + 0.22 * h3(c + 12.3);
		float keep = step(h3(c + 7.7), 0.75);
		best = min(best, mix(9.0, length(p - c - o) / r, keep));
	}
	return 1.0 - smoothstep(0.75, 1.0, best);
}

void vertex() {
	rest = COLOR.rgb;
}

void fragment() {
	vec3 p = rest * vec3(3.0, 3.0, 4.0) + seed;   // (about metres: the model's 0.35 m)
	// shades of its own colour: big soft blotches and fine fur grain
	float n = fbm(p * 6.0);
	float grain = vnoise(p * 70.0);
	vec3 col = base_col * (0.55 + 0.9 * n) * (0.85 + 0.3 * grain);
	// patches of the second colour
	float pm = smoothstep(1.0 - patches - 0.06, 1.0 - patches + 0.06, fbm(p * 2.4 + 4.0));
	col = mix(col, patch_col * (0.7 + 0.6 * fbm(p * 5.0 + 9.0)) * (0.9 + 0.2 * grain), pm);
	// the belly lighter, the back a little darker
	float up = rest.g;                                   // (height on the model, 0 .. ~0.7)
	col *= mix(1.25, 0.9, smoothstep(0.15, 0.55, up));
	// small spots on its back
	float back = smoothstep(0.4, 0.6, up);
	float s = spot(p * 18.0) * back * step(h3(floor(p * 18.0) + seed), spots + 0.25);
	col = mix(col, spot_col, s * 0.9);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
