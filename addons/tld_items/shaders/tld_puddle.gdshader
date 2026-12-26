shader_type spatial;
// A puddle: wet, dark ground with a shiny water film in the middle, a ragged edge (noise,
// different for each by seed). The plane is 2x2 scaled to the puddle's radius.
render_mode blend_mix, depth_draw_never, cull_back;

uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.16, 0.14, 0.12);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ang = atan(p.y, p.x);
	float edge = 0.78 + 0.16 * noise(vec2(cos(ang), sin(ang)) * 2.3 + seed) + 0.08 * noise(p * 6.0 + seed);
	float d = length(p) / edge;
	float wet = 1.0 - smoothstep(0.85, 1.0, d);           // the wet ground reaches the edge
	float film = 1.0 - smoothstep(0.45, 0.8, d);          // standing water in the middle
	if (wet <= 0.001) { discard; }
	ALBEDO = tint * mix(1.0, 0.7, film);
	ALPHA = wet * mix(0.55, 0.8, film);
	ROUGHNESS = mix(0.45, 0.03, film);
	SPECULAR = mix(0.5, 1.0, film);
	METALLIC = 0.0;
}
