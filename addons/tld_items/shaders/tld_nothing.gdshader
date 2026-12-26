shader_type spatial;
// Draws nothing: a part of a mesh taken off (hair, moustache, eyebrows: tld_looks.gd).
render_mode unshaded, shadows_disabled;

void vertex() {
	POSITION = vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	discard;
}
