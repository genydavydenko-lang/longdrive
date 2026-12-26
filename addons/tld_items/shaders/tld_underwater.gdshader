// The view under a lake's water (tld_in_water.gd): what's further off fades into the water's own
// colour, as far as the surface over you; darker the deeper you are.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float up = 1.0;          // m: the surface over the eye
uniform float light = 1.0;       // 0 night .. 1 day
uniform float density = 0.1;
uniform vec3 near_color : source_color = vec3(0.14, 0.42, 0.42);
uniform vec3 deep_color : source_color = vec3(0.03, 0.24, 0.32);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(raw, 0.000001), 1.0);
	vec3 p = v.xyz / v.w;
	float d = length(p);
	vec3 dir = (INV_VIEW_MATRIX * vec4(p / d, 0.0)).xyz;
	// (out through the surface: as if through a few metres more - looking up it was as bright as day)
	if (dir.y > 0.001 && up / dir.y < d) {
		d = min(d, up / dir.y + 6.0 * smoothstep(0.0, 1.5, d - up / dir.y));
	}
	float dim = exp(-up * 0.08);
	vec3 c = mix(deep_color, near_color, clamp(dim * (0.45 + 0.55 * dir.y), 0.0, 1.0));
	ALBEDO = c * dim * mix(0.02, 1.35, light);
	ALPHA = clamp(1.0 - 0.86 * exp(-d * density), 0.0, 1.0);
}
