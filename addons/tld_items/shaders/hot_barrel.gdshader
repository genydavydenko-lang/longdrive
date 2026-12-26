shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// The machine gun's barrel glowing at its end (tld_muzzle_fire.gd): laid over the gun's metal.
uniform vec3 mouth;          // the barrel's mouth, the mesh's own frame
uniform mat3 to_metres;      // that frame to metres (turned with it)
uniform float heat = 0.0;    // 0 cold .. 1
uniform float reach = 0.13;  // m back from the mouth it glows
varying float off;

void vertex() { off = length(to_metres * (VERTEX - mouth)); }

void fragment() {
	// (cooling, it goes dark from the back on, and from yellow-orange to a dull red)
	float t = heat * (1.0 - smoothstep(0.0, reach * (0.35 + 0.65 * heat), off));
	vec3 c = mix(vec3(0.5, 0.02, 0.0), vec3(1.0, 0.2, 0.02), smoothstep(0.1, 0.6, t));
	c = mix(c, vec3(1.0, 0.5, 0.12), smoothstep(0.65, 1.0, t));
	ALBEDO = c * (0.4 + 2.2 * t);
	ALPHA = clamp(t * 1.4, 0.0, 0.95);
}
