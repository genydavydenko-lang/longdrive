// (alapok_mirror) Stereo 3D's one-camera way (alapok_stereo, Fast) reads each pixel's depth
// at the end and keeps it in the picture's alpha. Over the glass that would be the glass's
// own depth: the reflection would look flat, painted on it. This pass (the glass's next
// pass) multiplies the alpha so that what the stereo pass makes of it is the depth of the
// reflected thing instead - behind the glass. The reflection picture keeps its depth in its
// alpha the same way (the mirror draws it with the stereo depth pass). The glass's real
// depth stays (a wall right behind the glass doesn't hide it).
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D view_a : filter_nearest;   // the reflection, its depth in alpha
uniform float convergence = 4.0;
uniform vec3 plane_point;    // the glass (world)
uniform vec3 plane_normal;   // its front (world, unit)
uniform vec3 eye_a;          // the main eye: only its picture gets the reflection's depth
uniform vec3 eye_c;          // another view's camera (the second view): left flat
uniform bool has_c = false;

void vertex() {
	VERTEX += NORMAL * 0.001;   // (a hair in front of the glass: drawn where the glass is seen)
}

float at_depth(float z) {   // as the stereo pass: 0 at the screen .. 1 far away
	return clamp(1.0 - convergence / max(z, 0.001), 0.0, 1.0);
}

void fragment() {
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	float dr = clamp((1.0 - texture(view_a, uv).a) / 0.9, 0.0, 1.0);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ez = max(dot(eye - plane_point, plane_normal), 1e-4);   // the eye's distance from the glass
	// (the reflection camera's depth: from the eye's mirror image behind the glass, along the
	// glass's normal; on the ray through here a point that deep is this many times as far as
	// the glass)
	float zr = dr > 0.995 ? 1e6 : max(convergence / (1.0 - dr), ez);
	vec3 v = eye + (p - eye) * (zr / ez);
	float dv = at_depth(-(VIEW_MATRIX * vec4(v, 1.0)).z);
	float dg = at_depth(-VERTEX.z);
	ALBEDO = vec3(1.0);   // (multiplied: the colours stay)
	ALPHA = clamp((1.0 - 0.9 * dv) / (1.0 - 0.9 * dg), 0.0, 1.0);
	if (has_c && distance(eye, eye_c) < distance(eye, eye_a)) {
		ALPHA = 1.0;   // (another view's picture: its reflection is flat on the glass)
	}
}
