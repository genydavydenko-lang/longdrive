// Flat clouds (Cloud style "Flat"): one big horizontal sheet at the cloud height that
// follows the camera. Seen from below it covers the sky, from above it covers the ground.
// The cover is the same as the 3D puffs and the ground's cloud shadows (cloud_coverage),
// with its edges warped and frayed by smaller noise so they're ragged, not smooth blobs.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// (no world fog on it: it fades out by itself into the distance instead)
// The same sheet and shader from below and above, at any draw distance.

uniform vec3 origin_offset = vec3(0.0);
uniform float cloud_thresh = 0.55;
uniform vec3 cloud_lit = vec3(1.0);       // sun (or moon) light on the clouds
uniform vec3 cloud_amb = vec3(0.6);       // sky light
uniform vec3 sun_dir = vec3(0.3, 0.8, -0.5);
uniform float fade_end = 100000.0;  // draw distance: like the puffs, by horizontal distance

varying vec3 v_world;

// Baked noise (Clouds.noise_table(), from the seed - the terrain's own table when they share
// one): one filtered texture read per sample. MUST match Clouds.tnoise().
uniform sampler2D noise_tab : filter_linear, repeat_enable;

float tn(vec2 p, int k) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(float((k * 37 + 11) & 255), float((k * 91 + 47) & 255));
	return texture(noise_tab, (mod(i + o, 256.0) + f + 0.5) / 256.0).r;
}

float tfbm4(vec2 p, int k) {
	return (tn(p, k) * 0.5 + tn(p * 2.0, k + 1) * 0.25 + tn(p * 4.0, k + 2) * 0.125 + tn(p * 8.0, k + 3) * 0.0625) / 0.9375;
}

// MUST match Clouds.coverage()
float cloud_coverage(vec2 w) {
	return tfbm4(w / 6000.0, 101) * 0.65 + tn(w / 1500.0, 105) * 0.35;
}

// Beyond 90 % of the camera's far plane (= the draw distance) positions are pulled in along
// their own view ray into the last few % before it: same pixels, still drawn, and the depth
// order stays right (a flat clamp to the far plane had put far clouds in front of nearer
// mountains). Terrain that far is already all but faded into the fog.
vec3 squeeze_far(vec3 vp, float far_d) {
	float zd = -vp.z;
	float a = far_d * 0.9;
	float b = far_d * 0.995;
	if (zd > a) {
		float zn = a + (b - a) * (1.0 - exp(-(zd - a) / (b - a)));
		vp *= zn / zd;
	}
	return vp;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// past the camera's far plane (high clouds, short draw distance): still drawn, see squeeze_far
	POSITION = PROJECTION_MATRIX * vec4(squeeze_far((VIEW_MATRIX * vec4(v_world, 1.0)).xyz, fade_end), 1.0);
}

void fragment() {
	vec2 w = v_world.xz + origin_offset.xz;
	// warp: bends the outlines; fray: small lumps along the edges
	vec2 warp = vec2(tn(w / 2200.0, 201), tn(w / 2200.0, 203)) - 0.5;
	float c = cloud_coverage(w + warp * 700.0);
	// fine detail: two more, smaller octaves (55 m, 22 m) so edges and texture stay crisp
	// even right overhead - cheap compared with drawing it
	float fray = tn(w / 380.0, 205) * 0.45 + tn(w / 140.0, 207) * 0.3
		+ tn(w / 55.0, 209) * 0.15 + tn(w / 22.0, 211) * 0.1;
	c += (fray - 0.5) * 0.18;
	// sharper towards the camera (crisp overhead), softer far away (no shimmer)
	float edge = mix(0.025, 0.08, smoothstep(2000.0, 20000.0, length(v_world - CAMERA_POSITION_WORLD)));
	float cov = smoothstep(cloud_thresh, cloud_thresh + edge, c);
	if (cov < 0.004) {
		discard;
	}
	float thick = smoothstep(cloud_thresh + 0.02, cloud_thresh + 0.32, c);
	// below: thin edges bright, thick middles grey; above: the sunlit tops
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - v_world);
	float above = step(0.0, to_cam.y);   // camera above the sheet
	vec3 under = mix(cloud_lit * 0.9 + cloud_amb * 0.4, cloud_amb * 0.8 + cloud_lit * 0.2, thick * 0.75);
	under *= 0.9 + 0.2 * fray;   // (lumpy shading, not a flat fill)
	// tops: lumpy relief (the fine noise as height, lit from the sun's side) and greyer
	// thin edges, so from above they read as cloud, not a white film or haze
	float relief = tn(w / 140.0 + vec2(0.35, 0.0) * sun_dir.xz, 207) - tn(w / 140.0, 207);
	vec3 top = cloud_lit * (0.55 + 0.35 * fray + 0.9 * relief) * mix(0.8, 1.05, thick) + cloud_amb * 0.4;
	vec3 col = mix(under, top, above);
	// a bit of glow looking towards the sun through thin cloud
	col += cloud_lit * pow(max(dot(-to_cam, sun_dir), 0.0), 8.0) * 0.3 * (1.0 - thick);
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(20000.0, 70000.0, dist);   // soft into the distance
	fade *= 1.0 - smoothstep(fade_end * 0.75, fade_end, length(v_world.xz - CAMERA_POSITION_WORLD.xz));
	ALBEDO = col;
	// from above: denser (thin parts were a see-through haze over the ground) and a crisper edge
	float a = mix(cov * 0.92, smoothstep(0.0, 0.5, cov) * mix(0.7, 0.98, thick), above);
	ALPHA = a * fade;
}
