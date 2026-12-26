shader_type spatial;
// The thread of smoke curling up from a gun's barrel (tld_gun_smoke.gd): a ribbon turned to the
// eye, soft across, its smoke in fine streaks along it that tear open as it thins out.
// UV.x across (0..1), UV.y along it (m), UV2.x its age 0..1, UV2.y the strand's seed.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float age = clamp(UV2.x, 0.0, 1.0);
	float n1 = texture(noise, vec2(UV.x * 0.35 + UV2.y, UV.y * 0.9 + UV2.y * 3.1)).r;
	float n2 = texture(noise, vec2(UV.x * 0.9 - UV2.y * 2.0, UV.y * 2.3)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float edge = pow(max(1.0 - x * x, 0.0), 1.6);
	float streak = mix(1.0, smoothstep(0.3, 0.72, n), clamp(age * 1.6, 0.0, 0.9));
	float alpha = edge * streak * COLOR.a;
	alpha *= clamp((-VERTEX.z - 0.1) / 0.2, 0.0, 1.0);   // (close to the eye: thinner)
	if (!(alpha > 0.003)) {
		discard;   // (a NaN too)
	}
	NORMAL = normalize(vec3(x * 0.7, 0.45, 0.8));   // (lit as a round thread, some from above)
	ALBEDO = COLOR.rgb * mix(0.86, 1.0, n);
	BACKLIGHT = ALBEDO * 0.6;
	ROUGHNESS = 1.0;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
