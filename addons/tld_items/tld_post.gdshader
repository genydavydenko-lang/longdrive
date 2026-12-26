// TLD's screen pass (tld_post.gd puts it in front of the main view): the clouds' shadows on
// everything (the ground, the road, the cars, the houses). One quad covering the screen, after
// everything solid is drawn: it reads the picture and its depth, and gives it back darker under
// a cloud.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled,
		shadows_disabled, ambient_light_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

// the cloud shadows (as the terrain had them: alapok_terrain's cloud_shade)
uniform float cloud_shadow = 0.0;
uniform float cloud_thresh = 0.55;
uniform float cloud_height = 2200.0;
uniform vec3 sun_dir = vec3(0.3, 0.8, -0.5);
uniform bool flat_clouds = false;
uniform sampler2D noise_tab : filter_linear, repeat_enable;
uniform vec3 origin_offset = vec3(0.0);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);   // (the quad: the whole screen)
}

// MUST match alapok_terrain's tn / cloud_coverage (the same noise table: Clouds.coverage())
float tn(vec2 p, int k) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(float((k * 37 + 11) & 255), float((k * 91 + 47) & 255));
	return texture(noise_tab, (mod(i + o, 256.0) + f + 0.5) / 256.0).r;
}

float cloud_coverage(vec2 w) {
	float f = (tn(w / 6000.0, 101) * 0.5 + tn(w / 3000.0, 102) * 0.25 + tn(w / 1500.0, 103) * 0.125
			+ tn(w / 750.0, 104) * 0.0625) / 0.9375;
	return f * 0.65 + tn(w / 1500.0, 105) * 0.35;
}

float cloud_shade(vec3 wpos) {
	vec3 sd = normalize(sun_dir);
	if (cloud_shadow <= 0.0 || sd.y < 0.03) {
		return 1.0;
	}
	vec2 sp = wpos.xz + sd.xz / sd.y * (cloud_height - wpos.y);
	float c;
	if (flat_clouds) {
		vec2 warp = vec2(tn(sp / 2200.0, 201), tn(sp / 2200.0, 203)) - 0.5;
		c = cloud_coverage(sp + warp * 700.0);
		c += (tn(sp / 380.0, 205) * 0.6 + tn(sp / 140.0, 207) * 0.4 - 0.5) * 0.16;
	} else {
		c = cloud_coverage(sp);
	}
	return 1.0 - cloud_shadow * smoothstep(cloud_thresh - 0.02, cloud_thresh + 0.14, c);
}

// where the pixel is: its view-space point (and whether it's the sky)
vec3 view_at(vec2 uv, mat4 inv_proj, out bool sky) {
	float d = texture(depth_tex, uv).r;
	sky = d <= 0.0;   // (Forward+: the far plane is 0)
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	bool sky;
	vec3 vp = view_at(uv, INV_PROJECTION_MATRIX, sky);
	if (sky) {
		// (nothing falls on it: left as it is. In 3D (alapok_stereo) the sky is a picture of its
		// own, filled in where nothing's drawn: painted over here, it was black - owner, 2026-12-25)
		discard;
	}
	float dist = length(vp);

	vec3 col = textureLod(screen_tex, uv, 0.0).rgb;

	// the cloud shadows: darker where the sun's ray from the point passes a cloud
	if (cloud_shadow > 0.0) {
		vec3 wpos = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz + origin_offset;
		float fade = 1.0 - smoothstep(2000.0, 5000.0, dist);
		col *= mix(1.0, cloud_shade(wpos), fade);
	}
	ALBEDO = col;
	ALPHA = 1.0;
}
