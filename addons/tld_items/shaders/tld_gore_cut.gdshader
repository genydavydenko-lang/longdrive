shader_type spatial;
// A cut through flesh, on a disc (its top, +Y): wet red meat with darker fibres, the white
// bone in the middle (its marrow darker), dark vessels here and there, the skin's edge round.

varying vec2 p;      // object x/z
varying float top;   // 1 on the top face

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	p = VERTEX.xz;
	top = step(0.0, VERTEX.y) * step(0.5, NORMAL.y);
}

void fragment() {
	float r = length(p) / 0.15;
	float a = atan(p.y, p.x);
	// meat: red, fibres across, darker toward the edge
	float fib = noise(vec2(a * 6.0, r * 14.0)) * 0.6 + noise(p * 90.0) * 0.4;
	vec3 col = mix(vec3(0.42, 0.03, 0.03), vec3(0.62, 0.1, 0.08), fib);
	col = mix(col, vec3(0.25, 0.01, 0.015), smoothstep(0.7, 0.95, r));
	// fat / tissue streaks
	col = mix(col, vec3(0.8, 0.6, 0.5), smoothstep(0.82, 0.9, noise(p * 40.0 + 3.0)) * 0.6);
	// vessels: dark round holes
	vec2 vp = p * 55.0;
	float v = smoothstep(0.12, 0.05, length(fract(vp) - 0.5)) * step(0.82, hash(floor(vp)));
	col = mix(col, vec3(0.12, 0.0, 0.01), v * step(r, 0.85) * step(0.32, r));
	// the bone: off-white ring, its marrow inside
	vec2 bc = p - vec2(0.0, 0.025);
	float br = length(bc) / 0.15;
	col = mix(col, vec3(0.9, 0.86, 0.76), smoothstep(0.24, 0.22, br));
	col = mix(col, vec3(0.55, 0.18, 0.12), smoothstep(0.13, 0.11, br));
	// the skin's edge
	col = mix(col, vec3(0.32, 0.27, 0.22), smoothstep(0.93, 0.98, r));
	// the sides of the disc: just dark flesh
	col = mix(vec3(0.3, 0.02, 0.02), col, top);
	ALBEDO = col;
	ROUGHNESS = mix(0.25, 0.5, fib);   // wet
	SPECULAR = 0.6;
}
