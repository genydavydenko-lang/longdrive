// (alapok_stereo) The last pass, over everything the window drew. With 3D on the HUD and
// menus come from their own picture (hud_tex: drawn over see-through black, so their alpha
// is how much they cover - Stereo._sync_hud); the world comes from the eye pictures. Each eye gets its world with the HUD over
// it at screen depth, then the eyes are put together in the chosen format. Without 3D
// (grayscale only) it just greys the window's picture.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;   // (3D off: the window's picture, to grey)
uniform sampler2D hud_tex : filter_linear;   // (3D on: the HUD alone, its alpha how much it covers)
uniform sampler2D mono_tex : filter_nearest;   // one camera: the world, depth in alpha
uniform sampler2D mono_col : filter_linear;    // (the same picture, smoothly sampled for its colours)
uniform sampler2D sky_tex : filter_linear;     // one camera: the sky alone (where the world picture has nothing)
uniform sampler2D left_tex : filter_linear;    // two cameras
uniform sampler2D right_tex : filter_linear;
uniform bool stereo = false;
uniform bool real_cams = false;
// 0 red / cyan, 1 red / cyan simple, 2 side by side, 3 side by side half (squeezed),
// 4 picture + depth, 5 picture + depth half
uniform int format = 0;
uniform bool swap = false;
uniform float gray = 0.0;
uniform float parallax = 0.03;
uniform float gamma = 1.0;   // the brightness setting (the world only, as core's own pass)
uniform float contrast = 1.0;     // ... and contrast, saturation
uniform float saturation = 1.0;
// HUD parts drawn at the depth of what's behind them (the crosshair): their rects in
// screen uv (x, y, w, h) and how far each eye's copy moves (part of an eye's width).
uniform int lift_count = 0;
uniform vec4 lift_rect[4];
uniform float lift_shift[4];
// A picture in the HUD drawn in 3D too (the second view): where (screen uv), and its own
// eye pictures (inset_mode 1: one camera, depth in alpha; 2: left / right).
uniform int inset_mode = 0;
uniform vec4 inset_rect;
uniform sampler2D inset_mono : filter_nearest;
uniform sampler2D inset_col : filter_linear;
uniform sampler2D inset_sky : filter_linear;
uniform sampler2D inset_left : filter_linear;
uniform sampler2D inset_right : filter_linear;

const vec3 LUM = vec3(0.299, 0.587, 0.114);

bool inside_rect(vec2 p, vec4 r) {
	return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}
const int STEPS = 20;

// 0 at the screen .. 1 far away. The nearest of this pixel and its two side neighbours:
// edge pixels (anti-aliasing blends near and far there, which would read as a made-up
// depth in between) go with the near thing they're the edge of.
// (the main picture, or with `ins` the 3D picture in the HUD: one warp for both, so the
// shader holds its loop once per eye - it's long to compile)
float alpha_in(bool ins, vec2 uv) {
	return ins ? texture(inset_mono, uv).a : texture(mono_tex, uv).a;
}

// (nothing drawn there - alpha 0, as everything solid keeps at least 0.1 - is sky: from the sky
// picture; in between, something see-through over the sky, a cloud: that much of it; no wall in the 3D scene, whose depth near the far end was too coarse)
vec3 colour_in(bool ins, vec2 uv) {
	vec3 col = ins ? texture(inset_col, uv).rgb : texture(mono_col, uv).rgb;
	float covers = alpha_in(ins, uv) / 0.1;
	if (covers < 0.98) {
		vec3 sky = ins ? texture(inset_sky, uv).rgb : texture(sky_tex, uv).rgb;
		// (added up as light, not as screen values: those came out too bright)
		return covers < 0.05 ? sky : pow(pow(col, vec3(2.2)) + pow(sky, vec3(2.2)) * (1.0 - covers), vec3(1.0 / 2.2));
	}
	return col;
}

float depth_in(bool ins, vec2 uv) {
	float px = 1.0 / float(ins ? textureSize(inset_mono, 0).x : textureSize(mono_tex, 0).x);
	float a = max(alpha_in(ins, uv), max(alpha_in(ins, uv - vec2(px, 0.0)), alpha_in(ins, uv + vec2(px, 0.0))));
	return clamp((1.0 - a) / 0.9, 0.0, 1.0);
}

float depth_at(vec2 uv) {
	return depth_in(false, uv);
}

vec3 mono_at(vec2 uv) {
	return colour_in(false, uv);
}

// One camera: which pixel of its picture lands here in this eye. Every pixel is moved
// sideways by its depth (side * h * depth); scanning the possible sources finds the ones
// that land here, the nearest wins (it hides the others); where nothing lands (a gap
// opening beside something near) the far side is stretched in.
vec3 warped(bool ins, vec2 uv, float side) {
	float h = 0.5 * parallax;
	float span = h * 1.1;   // (a bit past the farthest shift: something at the very far end
	                        // lands exactly at the end of the scan, and rounding could miss it)
	float best_x = uv.x;
	float best_d = 2.0;
	float gap_x = uv.x - side * h;   // (if nothing at all lands here: as if far away)
	float gap_d = -1.0;
	float gap_near_x = gap_x;   // (the near thing's edge on the gap's other side)
	float px = uv.x;
	float pd = depth_in(ins, vec2(px, uv.y));
	float pe = side * h * pd;   // (where it lands minus here)
	for (int k = 1; k <= STEPS; k++) {
		float x = uv.x - side * span * float(k) / float(STEPS);
		float d = depth_in(ins, vec2(x, uv.y));
		float e = x + side * h * d - uv.x;
		if (pe * e <= 0.0) {
			if (abs(d - pd) < 0.15) {   // the same surface: it really lands here
				float den = pe - e;
				float t = abs(den) > 1e-7 ? clamp(pe / den, 0.0, 1.0) : 0.0;
				float sd = mix(pd, d, t);
				if (sd < best_d) {
					best_d = sd;
					best_x = mix(px, x, t);
				}
			} else if (max(d, pd) > gap_d) {   // a jump from near to far: a gap
				gap_d = max(d, pd);
				gap_x = d > pd ? x : px;
				gap_near_x = d > pd ? px : x;
			}
		}
		px = x;
		pd = d;
		pe = e;
	}
	if (best_d < 1.5) {
		return colour_in(ins, vec2(best_x, uv.y));
	}
	// A gap: the background there was hidden behind the near thing, so it's made up. The far
	// side's edge is stretched in, softened up and down (no hard streaks) and blended a
	// little with the near thing's edge on the other side.
	float py = 1.0 / float((ins ? textureSize(inset_mono, 0) : textureSize(mono_tex, 0)).y);
	vec3 far_c = vec3(0.0);
	for (int j = -2; j <= 2; j++) {
		far_c += colour_in(ins, vec2(gap_x, uv.y + float(j) * 1.5 * py));
	}
	far_c /= 5.0;
	return mix(far_c, colour_in(ins, vec2(gap_near_x, uv.y)), 0.25);
}

vec3 bright(vec3 c) {
	if (gamma != 1.0) {
		c = pow(max(c, vec3(0.0)), vec3(1.0 / gamma));
	}
	if (contrast != 1.0 || saturation != 1.0) {
		c = (c - 0.5) * contrast + 0.5;
		c = clamp(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, saturation), 0.0, 1.0);
	}
	return c;
}

// The world in one eye at uv, or the 3D picture where it is.
vec3 seen(vec2 uv, float side) {
	bool ins = inset_mode > 0 && inside_rect(uv, inset_rect);
	vec2 l = ins ? (uv - inset_rect.xy) / inset_rect.zw : uv;
	if (ins ? inset_mode == 2 : real_cams) {
		if (ins) {
			return bright(side < 0.0 ? texture(inset_left, l).rgb : texture(inset_right, l).rgb);
		}
		return bright(side < 0.0 ? texture(left_tex, uv).rgb : texture(right_tex, uv).rgb);
	}
	return bright(warped(ins, l, side));
}

vec3 grey(vec3 c) {
	return mix(c, vec3(dot(c, LUM)), gray);
}

bool inside(vec2 p, vec4 r) {
	return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}

// The HUD in one eye: as drawn, except the lifted parts, which move to their depth.
vec4 hud_at(vec2 uv, float side) {
	vec4 hud = texture(hud_tex, uv);
	for (int i = 0; i < lift_count; i++) {
		if (inside(uv, lift_rect[i])) {
			hud = vec4(0.0);   // (its own place: empty, unless its moved copy lands here)
		}
	}
	for (int i = 0; i < lift_count; i++) {
		vec2 from = uv - vec2(side * lift_shift[i], 0.0);
		if (inside(from, lift_rect[i])) {
			hud = texture(hud_tex, from);
		}
	}
	return hud;
}

// One eye: its world with the HUD over it (the HUD drawn over see-through black, so its
// colour already has its coverage in it).
vec3 eye(vec2 uv, float side) {
	vec4 hud = hud_at(uv, side);
	return grey(seen(uv, side) * (1.0 - hud.a) + hud.rgb);
}

// Picture + depth: the normal view (no shifting), with the HUD.
vec3 flat_view(vec2 uv) {
	vec4 hud = texture(hud_tex, uv);
	return grey(bright(mono_at(uv)) * (1.0 - hud.a) + hud.rgb);
}

// Picture + depth: the depth map (white at the screen, black far away); the HUD is white
// there (at the screen) as far as it covers.
vec3 depth_view(vec2 uv) {
	vec4 hud = texture(hud_tex, uv);
	float g = 1.0 - depth_at(uv);
	return vec3(g * (1.0 - hud.a) + hud.a);
}

vec3 to_lin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
vec3 to_srgb(vec3 c) { return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2)); }

// Red / cyan anaglyph, Dubois' least-squares way: the colours each eye's filter lets
// through, chosen to leak the least into the other eye (less ghosting than putting the
// left eye only in red).
vec3 anaglyph(vec3 l, vec3 r) {
	l = to_lin(l);
	r = to_lin(r);
	vec3 c = vec3(
		dot(vec3(0.456, 0.500, 0.176), l) + dot(vec3(-0.043, -0.088, -0.002), r),
		dot(vec3(-0.040, -0.038, -0.016), l) + dot(vec3(0.378, 0.734, -0.018), r),
		dot(vec3(-0.015, -0.021, -0.005), l) + dot(vec3(-0.072, -0.113, 1.226), r));
	return to_srgb(c);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col;
	if (!stereo) {
		col = grey(texture(screen_tex, uv).rgb);
	} else if (format == 0) {
		col = anaglyph(eye(uv, -1.0), eye(uv, 1.0));
	} else if (format == 1) {
		vec3 r = eye(uv, 1.0);   // simple (half-colour): red = the left eye's brightness, the rest the right eye's
		col = vec3(dot(eye(uv, -1.0), LUM), r.g, r.b);
	} else {
		// Side by side: the first picture (left eye, or the normal view) on the left, unless swapped.
		bool first = (uv.x < 0.5) != swap;
		vec2 huv = vec2(fract(uv.x * 2.0), uv.y);
		if (format >= 4) {
			col = first ? flat_view(huv) : depth_view(huv);
		} else {
			col = eye(huv, first ? -1.0 : 1.0);
		}
	}
	COLOR = vec4(col, 1.0);
}
