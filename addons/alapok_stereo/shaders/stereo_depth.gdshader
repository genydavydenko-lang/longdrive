// (alapok_stereo) One camera: the last thing drawn into the world picture. A full-screen
// quad that turns each pixel's depth into how far apart its two eye images should be and
// keeps that in the picture's alpha (1 = at the screen); the colours stay as they are.
// Things nearer than `convergence` stay at the screen (nothing pops out).
shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float convergence = 4.0;
// The eye camera this is for: where it is, and its projection's [0][0], [1][1], [3][2].
// Any other camera that sees render layer 20 (one copying the main camera's cull mask: the
// second view, a picture camera) skips it.
uniform vec3 eye_pos;
uniform vec3 eye_key;

bool is_eye(mat4 inv_view, mat4 proj) {
	vec3 key = abs(vec3(proj[0][0], proj[1][1], proj[3][2]));
	vec3 want = abs(eye_key);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// (Forward+ / Mobile hand shaders their own depth range - reversed, 0..1 - so [3][2]
	// isn't the camera's own: the place and the field of view tell the eye camera there)
	key.z = 0.0;
	want.z = 0.0;
#endif
	return distance(inv_view[3].xyz, eye_pos) < 0.01
			&& all(lessThan(abs(key - want), max(want * 0.001, vec3(1e-5))));
}

void vertex() {
	// The whole screen, whatever the camera; off screen for any other camera.
	POSITION = is_eye(INV_VIEW_MATRIX, PROJECTION_MATRIX) ? vec4(VERTEX.xy * 2.0, 0.0, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0);
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float z = -v.z / v.w;
	float d = clamp(1.0 - convergence / max(z, 0.001), 0.0, 1.0);
	ALBEDO = vec3(1.0);       // (multiplied: the colours stay as they are ...)
	ALPHA = 1.0 - 0.9 * d;   // (... and the alpha becomes the depth; 1 = at the screen. Never under
	// 0.1 for something solid: under that it's how much of the sky a cloud covers)
}
