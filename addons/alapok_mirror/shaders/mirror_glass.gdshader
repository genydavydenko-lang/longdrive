// (alapok_mirror) The glass: the reflection picture, flipped as a mirror shows it - the one
// made for the camera drawing it: the main camera, stereo 3D's right eye (alapok_stereo,
// Accurate), or another view (alapok_views' second view).
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D view_a : source_color, filter_linear;   // the main camera's (stereo: the left eye's)
uniform sampler2D view_b : source_color, filter_linear;   // stereo Accurate: the right eye's
uniform sampler2D view_c : source_color, filter_linear;   // another view's (the second view)
uniform vec3 eye_a;
uniform vec3 eye_b;
uniform vec3 eye_c;
uniform bool has_b = false;
uniform bool has_c = false;
// Fast stereo 3D: the reflection is see-through where it has nothing (its depth is in its
// alpha): the sky there comes from the mirror's sky-only picture.
uniform bool sky_fill = false;
uniform bool round_glass = false;   // a round mirror: nothing outside the circle in its square
uniform sampler2D view_a_n : filter_nearest;
uniform sampler2D sky_tex : source_color, filter_linear;

void fragment() {
	if (round_glass && length(UV - vec2(0.5)) > 0.5) {
		discard;
	}
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	// Each camera drawing the glass gets the reflection made for the camera nearest to it
	// (the second view's 3D eyes are a few cm from its camera, as stereo's are from the main one).
	vec3 cam = CAMERA_POSITION_WORLD;
	int pick = 0;
	float best = distance(cam, eye_a);
	if (has_b && distance(cam, eye_b) < best) {
		pick = 1;
		best = distance(cam, eye_b);
	}
	if (has_c && distance(cam, eye_c) < best) {
		pick = 2;
	}
	if (pick == 1) {
		ALBEDO = texture(view_b, uv).rgb;
	} else if (pick == 2) {
		ALBEDO = texture(view_c, uv).rgb;
	} else {
		ALBEDO = texture(view_a, uv).rgb;
		if (sky_fill && texture(view_a_n, uv).a < 0.01) {
			ALBEDO = texture(sky_tex, uv).rgb;
		}
	}
}
