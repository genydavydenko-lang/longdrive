shader_type spatial;
// Darázsszárny: füstös, áttetsző hártya erezettel, szivárványos csillogással.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D wing_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float opacity = 1.0;

void fragment() {
	vec4 t = texture(wing_tex, UV);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (fres * 1.5 + UV.x * 0.6 + vec3(0.0, 0.33, 0.67)));
	ALBEDO = t.rgb + irid * (0.08 + fres * 0.25);
	ALPHA = clamp(t.a + fres * 0.25, 0.0, 1.0) * opacity;
	// csillanás-szűrés: a kis, tükörsima felületeken (szem, páncél) a nap egy-egy pixelen
	// extrém fényesen csillanna meg, amit a ragyogás vibráló fénygömbbé fúj fel; ezért van
	// alsó határa az érdességnek, ami a távolsággal nő, és a lakkréteg is elhalványul
	float spec_far = smoothstep(4.0, 40.0, length(VERTEX));
	ROUGHNESS = mix(0.3, 0.6, spec_far);
	SPECULAR = 0.8;
}
