shader_type spatial;
// A dust particle: its colour is one uniform, the particle's own (vertex) colour gives only
// how see-through it is - so no bad vertex colour (black, not a number) can draw a black disc.
// (From the Creature Forest project, where it cured the same black discs.)
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear;
uniform vec4 dust_color : source_color = vec4(0.80, 0.70, 0.52, 1.0);

void vertex() {
	// (a billboard, turned by the particle's angle)
	mat4 mat_world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	mat_world = mat_world * mat4(vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0),
			vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat_world;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float a = texture(tex, UV).a * clamp(COLOR.a, 0.0, 1.0) * dust_color.a;
	if (!(a > 0.003)) {
		discard;   // (a NaN too)
	}
	ALBEDO = clamp(dust_color.rgb, vec3(0.0), vec3(1.0));
	ALPHA = clamp(a, 0.0, 1.0);
}
