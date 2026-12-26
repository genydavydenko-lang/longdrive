shader_type spatial;
// The scorpion (tld_scorpion.gd): its model baked to one unit long (feet at y 0, head at -z),
// each vertex knowing what it belongs to (CUSTOM0: kind, side, leg number; CUSTOM1: the joint
// it turns about). Its legs step (gait / stride), its claws peck and sway, its mouth chews,
// its tail sways; dead, its legs curl and its tail drops. Its colours: a base turning into a
// second one (legs, tail, sides), a lighter belly, darker bands, spots; its eyes glow red.

uniform vec3 base_col : source_color = vec3(0.36, 0.22, 0.1);
uniform vec3 tip_col : source_color = vec3(0.2, 0.12, 0.06);
uniform vec3 spot_col : source_color = vec3(0.9, 0.88, 0.8);
uniform float spots = 0.0;          // 0 none .. 1 many
uniform float spot_size = 0.3;      // of a cell
uniform float spot_scale = 26.0;    // cells along its length
uniform vec3 seed = vec3(0.0);
uniform float gait = 0.0;           // radians: its legs' cycle
uniform float stride = 0.0;         // 0 still .. 1 walking
uniform float peck = 0.0;           // -1 .. 1: its claws in / out
uniform float chew = 0.0;           // 0 .. 1
uniform float sway = 0.0;           // its tail, radians
uniform float dead = 0.0;           // 0 .. 1
uniform float eye_glow = 1.2;

varying vec3 rest;
varying float rest_ny;
varying float kind;

mat3 rot_y(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c)); }
mat3 rot_x(float a) { float c = cos(a), s = sin(a); return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c)); }
mat3 rot_z(float a) { float c = cos(a), s = sin(a); return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0)); }

void vertex() {
	rest = VERTEX;
	rest_ny = NORMAL.y;
	kind = CUSTOM0.x;
	float side = CUSTOM0.y;
	float idx = CUSTOM0.z;
	vec3 pivot = CUSTOM1.xyz;
	mat3 m = mat3(1.0);
	if (kind > 0.5 && kind < 1.5) {
		// a leg: three on a side, the 1st and 3rd of one side with the 2nd of the other
		float ph = gait + 3.14159 * mod(idx + (side > 0.0 ? 1.0 : 0.0), 2.0);
		float swing = sin(ph) * 0.32 * stride * side;
		float lift = max(cos(ph), 0.0) * 0.28 * stride;
		m = rot_y(swing) * rot_z(side * (lift + dead * 0.9));
		m = rot_y(side * dead * 0.5) * m;
	} else if (kind > 1.5 && kind < 2.5) {
		// a claw: a slow sway, pecking in and down
		float a = side * (0.07 * sin(TIME * 0.8 + seed.x + side) - peck * 0.3 - dead * 0.3);
		m = rot_y(a) * rot_x(-abs(peck) * 0.35 + dead * 0.2);
	} else if (kind > 2.5 && kind < 3.5) {
		// the mouth: chewing
		m = rot_y(sin(TIME * 22.0) * 0.25 * chew * (rest.x > 0.0 ? 1.0 : -1.0));
	} else if (kind < 0.5 || (kind > 4.5 && kind < 5.5)) {
		// the tail (from the body's back end; the sting all of it)
		float w = kind > 4.5 ? 1.0 : smoothstep(0.14, 0.4, VERTEX.z);
		pivot = vec3(0.0, 0.17, 0.14);
		m = rot_y(sway * w) * rot_x(dead * 0.55 * w);
	}
	VERTEX = m * (VERTEX - pivot) + pivot;
	NORMAL = normalize(m * NORMAL);
	TANGENT = normalize(m * TANGENT);
	BINORMAL = normalize(m * BINORMAL);
}

vec3 h3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

float cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = h3(i + g);
		// (not every cell has a spot)
		if (o.x > spots) continue;
		d = min(d, length(g + o - f));
	}
	return d;
}

void fragment() {
	if (kind > 3.5 && kind < 4.5) {
		ALBEDO = vec3(0.25, 0.0, 0.0);
		EMISSION = vec3(1.0, 0.05, 0.02) * eye_glow;
		ROUGHNESS = 0.15;
		SPECULAR = 0.8;
	} else {
		// the base into the second colour out along its legs and claws, down its tail
		float g = clamp(abs(rest.x) * 2.6 + max(rest.z - 0.05, 0.0) * 1.6 + (kind > 0.5 && kind < 2.5 ? 0.25 : 0.0), 0.0, 1.0);
		vec3 col = mix(base_col, tip_col, g);
		// a lighter belly, darker bands across the body and tail
		col = mix(col, col * 1.35 + vec3(0.04), smoothstep(0.0, -0.7, rest_ny) * 0.6);
		if (kind < 0.5)
			col *= 1.0 - smoothstep(0.82, 0.97, fract(rest.z * 24.0 + 0.3)) * 0.3;
		if (spots > 0.0) {
			float d = cells(rest * spot_scale + seed);
			col = mix(col, spot_col, smoothstep(spot_size, spot_size * 0.7, d));
		}
		ALBEDO = col;
		ROUGHNESS = 0.42;
		SPECULAR = 0.55;
	}
}
