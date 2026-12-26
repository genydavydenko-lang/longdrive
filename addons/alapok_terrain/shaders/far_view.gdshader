shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// Terrain's far view (terrain.gd, split view): what the far camera sees (everything from the
// split distance out, in its own depth range) drawn behind the main camera's near view. A
// full-screen quad at the main camera's far plane: anything the main camera drew is in front
// of it; the sky the main camera draws is behind it (hidden).
// Its depth comes from the camera's own projection, so it's right whichever way the renderer
// maps depth (Compatibility puts the far plane at -1).
// Each pixel looks up the far picture by the direction it looks in (not by its place on the
// screen), so any camera that draws it lines up: the main one, stereo 3D's eye cameras
// (off-axis, or half as wide), a second view looking elsewhere (it sees what of the far
// picture is in its view). Everything there is 2 km+ away, so a camera a few cm aside
// (an eye) sees it in the same direction.

// (no source_color, and no fixed decoding: the colours are measured. A strip of known greys
// (a ramp, linear albedo ramp_max * (i / (n - 1))^2) is drawn by the far camera in its
// picture's top left corner; each colour here is mapped back through it to the grey that
// gave it, and drawn as that - the main view then tone maps and encodes it the way the far
// camera did. So whatever the GPU does to the picture's colours (decoded by the driver on
// some, not on others: a paler far part), and whatever the tone mapping (the far camera
// uses the main view's own: in Compatibility each light pass is tone mapped on its own - a
// shadowed sun is one - so Filmic(ground) + Filmic(sun) near, Filmic(ground + sun) far was
// a darker, less red far part), the far part comes out as the near view would draw it.)
uniform sampler2D far_view : filter_linear, repeat_disable;   // (past its edge: the edge, not a copy)
uniform vec2 ramp_a = vec2(-1.0);   // the ramp's first and last step, middles (UV; x < 0: none)
uniform vec2 ramp_b = vec2(-1.0);
uniform float ramp_h = 0.0;         // its height (UV)
uniform float ramp_w = 0.0;         // its width (UV)
uniform int ramp_n = 16;
uniform float ramp_max = 2.0;
uniform int mode = 0;                // developer panel: 0 measured, 1 as it is
uniform float depth_at = 1000.0;   // view distance of the quad (just inside the main camera's far plane)
uniform mat4 far_proj;              // the far camera's projection ...
uniform mat3 far_rot;               // ... and world -> its view (its rotation, inverted)

varying vec3 world_dir;   // (linear across the screen, so interpolating it is exact)

void vertex() {
	vec4 clip = PROJECTION_MATRIX * vec4(0.0, 0.0, -depth_at, 1.0);
	POSITION = vec4(VERTEX.xy * clip.w, clip.z, clip.w);
	vec4 p = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 0.0, 1.0);   // this corner's direction
	vec3 v = p.xyz / p.w;
	world_dir = mat3(INV_VIEW_MATRIX) * (v / max(-v.z, 1e-6));
}

// The grey that gave this colour in the far picture (per channel, from the ramp).
vec3 unramp(vec3 c) {
	vec3 ps = texture(far_view, ramp_a).rgb;
	vec3 pv = vec3(0.0);
	vec3 r = vec3(-1.0);
	for (int i = 1; i < ramp_n; i++) {
		float t = float(i) / float(ramp_n - 1);
		vec3 cs = texture(far_view, mix(ramp_a, ramp_b, t)).rgb;
		vec3 cv = vec3(ramp_max * t * t);
		vec3 f = clamp((c - ps) / max(cs - ps, vec3(1e-5)), 0.0, 1.0);
		vec3 here = mix(pv, cv, f);
		vec3 take = step(r, vec3(-0.5)) * step(c, cs);   // (not found yet, and below this step)
		r = mix(r, here, take);
		ps = cs;
		pv = cv;
	}
	return mix(r, vec3(ramp_max), step(r, vec3(-0.5)));   // (brighter than the ramp: its top)
}

// Is what's at the ramp's place a ramp (dark to bright, never down)? Not, if something hid it
// or it wasn't where it was looked for: then the picture as it is (a little off, not wild).
bool ramp_ok() {
	vec3 p = texture(far_view, ramp_a).rgb;
	if (max(p.r, max(p.g, p.b)) > 0.1 || abs(p.r - p.g) + abs(p.g - p.b) > 0.06) {
		return false;
	}
	for (int i = 1; i < ramp_n; i++) {
		vec3 c = texture(far_view, mix(ramp_a, ramp_b, float(i) / float(ramp_n - 1))).rgb;
		if (any(lessThan(c, p - 0.01)) || abs(c.r - c.g) + abs(c.g - c.b) > 0.06) {
			return false;
		}
		p = c;
	}
	return p.g > 0.5;
}

// Where in the far picture the far camera saw a world direction.
vec2 far_uv(vec3 dir) {
	vec4 c = far_proj * vec4(far_rot * dir, 0.0);   // (w 0: a direction, no place)
	vec2 ndc = c.xy / c.w;
	return vec2(ndc.x, -ndc.y) * 0.5 + 0.5;   // (a picture's rows go down, the view's y up)
}

void fragment() {
	vec2 uv = far_uv(world_dir);
	bool ramp = ramp_a.x >= 0.0 && mode == 0 && ramp_ok();
	if (ramp_a.x >= 0.0 && uv.x < ramp_w && uv.y < ramp_h) {
		uv.y = ramp_h * 1.5;   // (the ramp itself: the picture just below it instead)
	}
	vec3 c = texture(far_view, uv).rgb;
	ALBEDO = ramp ? unramp(c) : c;
	ALPHA = 1.0;
}
