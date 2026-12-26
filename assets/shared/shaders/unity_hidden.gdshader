// Unity helpers that only ever showed to a special camera (TLD's grass displacement
// markers on the "displacement" layer): never drawn here.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void vertex() {
	POSITION = vec4(2.0, 2.0, 2.0, 1.0);   // (outside the view: nothing to draw)
}

void fragment() {
	discard;
}
