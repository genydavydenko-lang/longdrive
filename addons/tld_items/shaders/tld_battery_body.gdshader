shader_type spatial;
// The battery's box (AKKU1's "Cube", battery.tscn): light grey, worn and knocked about, with
// faint brownish stains; only its top (above the label) black; the Ménkü label (the sunk panel
// on its front) its own picture, as before. The terminals are other meshes: not this.
// Everything by the mesh's own coordinates (the box: -1..1, +y up, the label on +z).

uniform sampler2D label_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 grey : source_color = vec3(0.60, 0.60, 0.58);
uniform vec3 brown : source_color = vec3(0.46, 0.34, 0.23);
uniform vec3 black : source_color = vec3(0.035, 0.035, 0.037);
uniform float lid_from = 0.80;    // (mesh y) black from here up: just over the label
uniform float stains = 0.6;       // how strong the brown spots are (0 none .. 1 full)
uniform float bumps = 0.35;       // the little dents' strength
uniform float x_scale = 1.42513;  // (the Cube node's own x scale: the noise kept round)

varying vec3 lp;
varying vec3 ln;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

// dents and dings (a height: its slope tips the surface)
float dents(vec3 p) {
	return fbm(p * 2.2 + vec3(4.0)) * 0.6 + vnoise(p * 9.0) * 0.4;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 p = vec3(lp.x * x_scale, lp.y, lp.z);
	bool label = ln.z > 0.9 && lp.z > 0.92 && lp.z < 0.95 && abs(lp.x) < 0.8 && abs(lp.y) < 0.8;
	if (label) {
		// the Ménkü picture: as the model's own material showed it
		ALBEDO = texture(label_tex, UV).rgb;
		ROUGHNESS = 0.5;
	} else {
		float edge = 1.0 - smoothstep(0.9, 0.99, max(max(abs(ln.x), abs(ln.y)), abs(ln.z)));   // (the bevelled edges)
		float mottle = fbm(p * 3.0);
		float fine = vnoise(p * 40.0);
		// scratches: thin streaks two ways, only here and there
		float s1 = vnoise(vec3(p.x * 2.0, p.y * 70.0 + p.x * 9.0, p.z * 2.0));
		float s2 = vnoise(vec3(p.x * 60.0 + p.y * 14.0, p.y * 3.0, p.z * 60.0 + p.y * 14.0));
		float where = smoothstep(0.45, 0.7, fbm(p * 1.6 + vec3(7.0)));
		float scratch = max(smoothstep(0.86, 0.93, s1), smoothstep(0.88, 0.95, s2)) * where;
		// chips: small dark knocks, more on the edges
		float chip = smoothstep(0.87, 0.92, vnoise(p * 11.0 + vec3(3.0)) + edge * 0.1);
		if (lp.y > lid_from) {
			vec3 c = black * (0.8 + 0.5 * mottle) + vec3(0.02) * fine;
			c = mix(c, vec3(0.16, 0.15, 0.14), scratch * 0.6 + edge * 0.25 * mottle);
			c = mix(c, vec3(0.20, 0.16, 0.12), smoothstep(0.62, 0.8, fbm(p * 4.0 + vec3(11.0))) * 0.35);   // (dust)
			ALBEDO = c;
			ROUGHNESS = clamp(0.55 + 0.25 * mottle + scratch * 0.15, 0.0, 1.0);
		} else {
			vec3 c = grey * (0.88 + 0.22 * mottle) * (0.96 + 0.08 * fine);
			// grime: darker toward the bottom and in the corners
			float low = 1.0 - smoothstep(-1.0, -0.2, lp.y);
			c *= 1.0 - 0.22 * low * (0.5 + mottle);
			// faint brown stains (rust / dirt)
			float sp = fbm(p * 2.6 + vec3(21.0, 5.0, 13.0));
			float spot = smoothstep(0.52, 0.72, sp) * (0.6 + 0.4 * vnoise(p * 18.0));
			spot = max(spot, smoothstep(0.55, 0.75, fbm(p * 6.0 + vec3(2.0))) * 0.5);
			c = mix(c, brown * (0.8 + 0.4 * fine), spot * stains + low * 0.18 * stains);
			// worn edges: lighter, a little brown
			c = mix(c, vec3(0.80, 0.78, 0.74), edge * 0.35 * mottle);
			c = mix(c, vec3(0.88, 0.87, 0.85), scratch * 0.55);
			c = mix(c, vec3(0.30, 0.28, 0.26), chip * 0.5);
			ALBEDO = c;
			ROUGHNESS = clamp(0.62 + 0.2 * mottle + spot * 0.15 - scratch * 0.15, 0.0, 1.0);
		}
		// the dents: the surface tipped by the height's slope (in the mesh's space, along the face)
		float e = 0.02;
		float h = dents(p);
		vec3 g = vec3(dents(p + vec3(e, 0, 0)) - h, dents(p + vec3(0, e, 0)) - h, dents(p + vec3(0, 0, e)) - h) / e;
		g -= ln * dot(g, ln);
		vec3 gv = (VIEW_MATRIX * (MODEL_MATRIX * vec4(g, 0.0))).xyz / max(length(MODEL_MATRIX[1].xyz), 1e-5);   // (the model's scale taken off)
		NORMAL = normalize(NORMAL - bumps * 0.08 * gv);
	}
}
