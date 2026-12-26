shader_type spatial;
// The huge billboards' steel frame: their own rusty paint (GREYRUSTY), laid on in metres from the
// three sides of each part - it was stretched once over a whole 28 m pole, blurred (the owner's).
// The picture isn't seamless: each repeat mirrored. Rust breaks it up in patches and runs; its small bumps are seen from near.

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 paint_size = vec2(2.0, 1.5);   // m
uniform float rust_size = 1.3;
uniform float bump_size = 0.9;

varying vec3 at;       // m, along the part's own axes
varying vec3 facing;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	at = VERTEX * s;
	facing = NORMAL / s;
}

float h31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

vec2 mirrored(vec2 uv) {
	return abs(mod(uv, 2.0) - 1.0);
}

void fragment() {
	vec3 w = pow(abs(normalize(facing)), vec3(8.0));
	w /= w.x + w.y + w.z;
	vec2 px = vec2(at.z, -at.y);
	vec2 py = at.xz;
	vec2 pz = vec2(at.x, -at.y);
	vec3 c = texture(paint, mirrored(px / paint_size + 0.31)).rgb * w.x
			+ texture(paint, mirrored(py / paint_size)).rgb * w.y
			+ texture(paint, mirrored(pz / paint_size + 0.67)).rgb * w.z;
	vec3 r = texture(rust, px / rust_size).rgb * w.x + texture(rust, py / rust_size).rgb * w.y + texture(rust, pz / rust_size).rgb * w.z;
	// patches some metres apart, runs down from them, a ragged edge where the paint is darker
	float n = noise(at * vec3(0.9, 0.35, 0.9)) * 0.55 + noise(at * vec3(5.0, 0.8, 5.0) + 7.0) * 0.3 + noise(at * 14.0) * 0.15;
	float k = smoothstep(0.56, 0.66, n + (0.45 - dot(c, vec3(0.333))) * 0.35);
	float shade = 0.82 + 0.36 * noise(at * vec3(0.3, 0.12, 0.3) + 3.0);   // (no two repeats alike)
	ALBEDO = mix(c * shade, r * 1.9, k * 0.85);
	ROUGHNESS = mix(0.62, 0.92, k);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	vec3 b = texture(bumps, px / bump_size).rgb * w.x + texture(bumps, py / bump_size).rgb * w.y + texture(bumps, pz / bump_size).rgb * w.z;
	vec2 t = (b.xy * 2.0 - 1.0) * mix(0.5, 1.1, k);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0001), NORMAL));
	NORMAL = normalize(NORMAL + side * t.x + cross(NORMAL, side) * t.y);
}
