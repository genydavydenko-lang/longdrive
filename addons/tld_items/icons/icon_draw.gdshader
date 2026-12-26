shader_type canvas_item;
// (tld_icon_shot.gd) A photograph into a simple drawing: small detail smoothed into patches of
// one colour (Kuwahara), a few shades, livelier; dark ink where the shape turns or stops.
render_mode blend_disabled, unshaded;
uniform sampler2D colours : filter_nearest, repeat_disable;
uniform sampler2D lines : filter_nearest, repeat_disable;
uniform float px = 4.0;          // pixels here to one of the finished icon's
uniform float patch_size = 1.5;  // of the finished icon's pixels
uniform float ink = 0.55;        // the inner lines' half width, the same
uniform float edge = 1.3;        // the outer line's width
uniform float shades = 5.0;
uniform vec3 ink_colour : source_color = vec3(0.07, 0.06, 0.08);

vec4 col(vec2 uv) {
	vec4 c = texture(colours, uv);
	return c;
}

vec3 smooth_colour(vec2 uv, vec2 t) {
	vec3 best = col(uv).rgb;
	float least = 1e9;
	float r = patch_size * px;
	for (int q = 0; q < 4; q++) {
		vec2 dir = vec2((q & 1) == 0 ? -1.0 : 1.0, (q & 2) == 0 ? -1.0 : 1.0);
		vec3 sum = vec3(0.0);
		vec3 sq = vec3(0.0);
		float n = 0.0;
		for (int y = 0; y <= 5; y++) {
			for (int x = 0; x <= 5; x++) {
				vec4 c = col(uv + dir * vec2(float(x), float(y)) / 5.0 * r * t);
				if (c.a > 0.5) {
					sum += c.rgb;
					sq += c.rgb * c.rgb;
					n += 1.0;
				}
			}
		}
		if (n > 3.0) {
			vec3 m = sum / n;
			vec3 v = sq / n - m * m;
			float s = v.r + v.g + v.b;
			if (s < least) {
				least = s;
				best = m;
			}
		}
	}
	return best;
}

float line_at(vec2 uv, vec2 t) {
	vec4 a = texture(lines, uv + vec2(-ink, 0.0) * px * t);
	vec4 b = texture(lines, uv + vec2(ink, 0.0) * px * t);
	vec4 c = texture(lines, uv + vec2(0.0, -ink) * px * t);
	vec4 d = texture(lines, uv + vec2(0.0, ink) * px * t);
	vec4 m = texture(lines, uv);
	if (min(min(a.a, b.a), min(c.a, d.a)) < 0.5) {
		return 0.0;
	}
	float turn = length(a.rg - b.rg) + length(c.rg - d.rg);
	// (a step in how far it is, not a slope: the second difference)
	float jump = abs(a.b + b.b - 2.0 * m.b) + abs(c.b + d.b - 2.0 * m.b);
	return max(smoothstep(0.28, 0.5, turn), smoothstep(0.02, 0.045, jump));
}

void fragment() {
	vec2 t = 1.0 / vec2(textureSize(colours, 0));
	vec4 here = col(UV);
	float in_it = step(0.35, here.a);
	float near_it = 0.0;
	float near_out = 0.0;
	for (int i = 0; i < 24; i++) {
		vec2 o = vec2(cos(float(i) * 0.2618), sin(float(i) * 0.2618)) * px * t;
		near_it = max(near_it, step(0.35, col(UV + o * edge).a));
		near_it = max(near_it, step(0.35, col(UV + o * edge * 0.5).a));
	}
	vec3 c = smooth_colour(UV, t);
	// lighter, livelier, in a few shades
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float up = pow(clamp(l, 0.0, 1.0), 0.72);
	float f = up * shades;
	float st = (floor(f) + smoothstep(0.35, 0.65, fract(f))) / shades;
	st = mix(0.14, 1.0, st);
	vec3 hue = c / max(l, 0.02);
	hue = mix(vec3(1.0), hue, 1.3);
	c = clamp(hue * st, 0.0, 1.0);
	c = mix(c, ink_colour, line_at(UV, t) * 0.85);
	COLOR = in_it > 0.5 ? vec4(c, 1.0) : vec4(ink_colour, near_it);
}
