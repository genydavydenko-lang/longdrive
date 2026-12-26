shader_type spatial;
// Water in a container: clear-ish, a little green-grey with depth, glossy, ripples that grow
// with how hard it's stirred (tld_bucket.gd: stir 0..1).
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform float stir = 0.0;
uniform vec3 tint : source_color = vec3(0.10, 0.40, 0.42);   // (the lakes' turquoise)
// The container's inside (its own frame): the surface only inside it - tipped, the level
// plane cut the tapered walls and the bottom, and stuck out behind the bucket (the user).
uniform mat4 to_box = mat4(1.0);
uniform vec4 inside = vec4(-1000.0, 1000.0, 1000.0, 1000.0);   // y bottom, y top, r bottom, r top

varying vec3 box_p;

void vertex() {
	box_p = (to_box * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wave(vec2 p, float t) {
	return sin(p.x * 31.0 + t * 5.3) * sin(p.y * 27.0 - t * 4.1)
			+ 0.6 * sin((p.x + p.y) * 47.0 + t * 7.7)
			+ 0.4 * sin((p.x - p.y) * 61.0 - t * 6.1);
}

void fragment() {
	float k = clamp((box_p.y - inside.x) / max(inside.y - inside.x, 0.001), 0.0, 1.0);
	if (box_p.y < inside.x || length(box_p.xz) > mix(inside.z, inside.w, k)) {
		discard;
	}
	vec2 p = UV;
	float t = TIME;
	float a = 0.0004 + 0.008 * stir;
	float e = 0.01;
	float h0 = wave(p, t);
	float hx = wave(p + vec2(e, 0.0), t);
	float hy = wave(p + vec2(0.0, e), t);
	vec3 nm = normalize(vec3((h0 - hx) * a / e * 3.0, (h0 - hy) * a / e * 3.0, 1.0));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = tint;
	ALPHA = clamp(0.05 + fres * 0.55, 0.0, 0.85);   // (the body under it gives the colour: this the mirror)
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.15 + fres * 0.6;   // (the sky only at a slant: from above it's the water you see)
}
