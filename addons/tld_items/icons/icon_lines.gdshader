shader_type spatial;
// (tld_icon_shot.gd) Which way a face looks (red, green) and how far it is (blue), as they are.
render_mode unshaded, cull_disabled, fog_disabled;
uniform float near = 0.0;
uniform float far = 1.0;
uniform bool skip = false;

vec3 as_is(vec3 c) {   // (the picture is written in sRGB: undone here)
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	if (skip) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	ALBEDO = as_is(vec3(n.xy * 0.5 + 0.5, clamp((-VERTEX.z - near) / (far - near), 0.0, 1.0)));
}
