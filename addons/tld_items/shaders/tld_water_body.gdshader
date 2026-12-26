shader_type spatial;
// The water in a container as a body (tld_bucket.gd): the container's inside as a mesh, all
// above the surface's plane cut away (plane_n / plane_d, in the mesh's frame). Its inner
// faces below the plane are what you see from above: they show as the surface itself (lit
// as the flat plane, with small ripples) coloured by how deep the water is under that point -
// water all the way down, never a sheet with the empty bucket showing under it.
// (creature-forest's potion liquid; its look the lakes' - tld_water.gdshader: clear, the
// light going turquoise then blue the further it goes through the water, the sky mirrored at
// a slant, the sun glinting - the user: "as nice as in the lakes")
render_mode blend_mix, cull_disabled, depth_draw_always, diffuse_burley, specular_schlick_ggx;

uniform vec3 plane_n = vec3(0.0, 1.0, 0.0);
uniform float plane_d = 0.0;
uniform float stir = 0.0;
uniform vec3 shallow_color : source_color = vec3(0.12, 0.52, 0.52);   // (the lakes' shallow_tint)
uniform vec3 deep_color : source_color = vec3(0.015, 0.12, 0.21);      // (the lakes' deep_color)
uniform vec3 absorb = vec3(1.65, 0.48, 0.33);   // per m through it (the lakes' x 3: a bucket is shallow)
uniform float depth_fade = 0.35;   // m: from the shallow colour to the deep

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float wave(vec2 p, float t) {
	return sin(p.x * 61.0 + t * 5.3) * sin(p.y * 53.0 - t * 4.1)
			+ 0.6 * sin((p.x + p.y) * 93.0 + t * 7.7)
			+ 0.4 * sin((p.x - p.y) * 121.0 - t * 6.1);
}

void fragment() {
	float above = dot(lp, plane_n) - plane_d;
	if (above > 0.0) {
		discard;
	}
	float depth = -above;
	if (!FRONT_FACING) {
		// seen from above, through the surface: the plane's normal, rippled
		vec3 u = normalize(cross(plane_n, abs(plane_n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 v = cross(plane_n, u);
		vec2 p = vec2(dot(lp, u), dot(lp, v));
		float a = 0.0003 + 0.005 * stir;
		float e = 0.004;
		float h0 = wave(p, TIME);
		float hx = wave(p + vec2(e, 0.0), TIME);
		float hy = wave(p + vec2(0.0, e), TIME);
		vec3 n = normalize(plane_n + u * (h0 - hx) * a / e * 4.0 + v * (h0 - hy) * a / e * 4.0);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
		float cos_v = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fres = 0.02 + 0.98 * pow(1.0 - cos_v, 5.0);
		// the light's way through the water to here and back: longer the flatter you look
		float path = depth / max(cos_v, 0.25);
		vec3 through = exp(-absorb * path);
		float deep_k = 1.0 - exp(-depth / depth_fade);
		vec3 water = mix(shallow_color, deep_color, deep_k);
		ALBEDO = water;
		// (clear where it's thin - the bucket's inside showing - the water's own colour deeper)
		ALPHA = clamp(1.0 - through.g * 0.75 + fres * 0.4, 0.3, 0.95);
		ROUGHNESS = 0.06;
		SPECULAR = 0.25 + fres * 0.5;   // (the sky mirrored at a slant, not straight down)
	} else {
		float t = clamp(depth / depth_fade, 0.0, 1.0);
		ALBEDO = mix(shallow_color, deep_color, t) * 0.8;
		ALPHA = 0.85;
		ROUGHNESS = 0.3;
		SPECULAR = 0.4;
	}
}
