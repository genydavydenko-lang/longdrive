// The Wheelborg's arm wires (tld_wheelborg.gd): swaying in the wind as the power lines do
// (tld_power.gd's wire shader) - both ends held, the middle most, along `along` (the wire's
// longest side, from `from` for `length`).
shader_type spatial;
render_mode cull_disabled;

uniform float wind = 1.0;
uniform float sway = 0.05;
uniform float phase = 0.0;
uniform vec3 along = vec3(0.0, 1.0, 0.0);
uniform float from = 0.0;
uniform float length = 1.0;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;

void vertex() {
	float t = clamp((dot(VERTEX, along) - from) / length, 0.0, 1.0);
	float w = sin(3.14159 * t) * sway;
	vec3 s = vec3(sin(TIME * 1.3 + phase), 0.0, cos(TIME * 1.05 + phase * 1.7)) * w * wind;
	s += vec3(sin(TIME * 3.7 + phase * 2.3), 0.0, sin(TIME * 2.9 + phase)) * w * 0.25 * wind;
	// (across the wire, not along it)
	s -= along * dot(s, along);
	VERTEX += s;
}

void fragment() {
	vec4 c = albedo;
	if (has_tex) {
		c *= texture(tex, UV);
	}
	ALBEDO = c.rgb;
	ROUGHNESS = 0.6;
}
