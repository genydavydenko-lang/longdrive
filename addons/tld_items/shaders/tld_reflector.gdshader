shader_type spatial;
// A road post's reflector (tld_roadside.gd): throws light back the way it came - lit by a
// car's lamps from near the eyes, it shines out bright; by the sun only a little.
render_mode cull_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.92, 0.75);
uniform float back = 14.0;     // how bright the light coming back is
uniform float tight = 6.0;     // how near the light must be to the eye's line

void fragment() {
	ALBEDO = color * 0.55;
	ROUGHNESS = 0.35;
	SPECULAR = 0.6;
}

void light() {
	float n = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += n * ATTENUATION * LIGHT_COLOR / PI;
	// (back toward the light: strongest where the light comes from beside the eye)
	float r = pow(max(dot(LIGHT, VIEW), 0.0), tight);
	float k = LIGHT_IS_DIRECTIONAL ? 0.15 : 1.0;
	DIFFUSE_LIGHT += r * ATTENUATION * LIGHT_COLOR * back * k;
}
