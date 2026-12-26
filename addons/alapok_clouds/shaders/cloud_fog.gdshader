// Full-screen "inside a cloud" fog, coloured like the clouds (same light uniforms).
// A quad drawn straight in clip space; Clouds sets fog_col and the alpha from `inside`.
// (Main view only: Layers.R_MAIN_ONLY.)
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, blend_mix, shadows_disabled;

uniform vec3 fog_col = vec3(0.86, 0.88, 0.92);
uniform float amount = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = fog_col;
	ALPHA = amount;
}
