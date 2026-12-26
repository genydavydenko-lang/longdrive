shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// (no world fog: puffs fade out by themselves towards the draw distance instead - fogged,
// they turned into hazy blobs against the unfogged sky and were then cut off)

// One cloud puff: a soft disc with a noisy edge, lit by the sun, shaded as if it were a ball.
// The disc faces the camera's POSITION (not its view direction), so turning the camera
// changes nothing about a puff - its lit side and noise stay put; only moving changes them,
// like the visible side of a real ball. Edges glow when looking towards the sun.
// INSTANCE_CUSTOM: x = brightness, y = random seed, z = opacity.
// sun_dir / sun_col / amb_col come from the scene's sun (Clouds).

uniform vec3 sun_dir = vec3(0.3, 0.8, -0.5);   // towards the sun
uniform vec3 sun_col = vec3(1.0, 0.95, 0.86);  // sun light (already scaled by its strength)
uniform vec3 amb_col = vec3(0.5, 0.55, 0.65);  // sky / ambient light
// soft particles: fade where the puff gets close to whatever is behind it (terrain, cars...)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft_range = 150.0;   // metres over which a puff fades into geometry
uniform float fade_end = 100000.0;  // draw distance: puffs fade out by HORIZONTAL distance,
                                    // from 75 % of it to it (high clouds reach a bit further)

varying float v_bright;
varying float v_seed;
varying float v_alpha;
varying vec3 v_right;   // puff's own axes, from the camera position (same for the whole quad)
varying vec3 v_up;
varying vec3 v_fwd;     // camera -> puff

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
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	// face the camera position (view-point billboard): stable when the camera only turns
	vec3 to_puff = center - CAMERA_POSITION_WORLD;
	float tl = length(to_puff);
	vec3 fwd = tl > 0.001 ? to_puff / tl : vec3(0.0, 0.0, -1.0);
	vec3 wup = abs(fwd.y) < 0.98 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(fwd, wup));
	vec3 up = cross(right, fwd);
	v_right = right;
	v_up = up;
	v_fwd = fwd;
	vec3 wpos = center + (right * VERTEX.x + up * VERTEX.y) * size;
	// past the camera's far plane (high clouds, short draw distance): still drawn, see squeeze_far
	POSITION = PROJECTION_MATRIX * vec4(squeeze_far((VIEW_MATRIX * vec4(wpos, 1.0)).xyz, fade_end), 1.0);
	v_bright = INSTANCE_CUSTOM.x;
	v_seed = INSTANCE_CUSTOM.y;
	// fade puffs out as the camera gets inside them (the full-screen cloud fog takes over)
	float d = distance(CAMERA_POSITION_WORLD, center);
	v_alpha = INSTANCE_CUSTOM.z * smoothstep(size * 0.2, size * 0.75, d);
	// ...and out towards the draw distance, so nothing is cut off at it
	v_alpha *= 1.0 - smoothstep(fade_end * 0.75, fade_end, length(center.xz - CAMERA_POSITION_WORLD.xz));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = p * 2.2 + vec2(v_seed * 17.0, v_seed * 31.0);
	float n = tn(q, 300) * 0.6 + tn(q * 2.3, 301) * 0.3 + tn(q * 5.1, 302) * 0.1;
	// (lumpier, cauliflower edges - a cumulus' - and a flatter base: they float on a level
	// where the air's too warm for them; the user's picture)
	float a = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.75);
	a *= 1.0 - smoothstep(0.42, 0.72, p.y + (n - 0.5) * 0.12);
	// The noise can push the outline outwards past the quad; this window always reaches zero
	// just inside the quad's edge (and its corners), so no puff is ever cut by a straight line.
	a *= 1.0 - smoothstep(0.75, 0.97, r);
	a *= v_alpha;
	if (a < 0.01) {
		discard;
	}
	// soft intersection: distance from this puff pixel to the scene behind it
	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
	vec4 vs = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float scene_dist = -vs.z / vs.w;
	float puff_dist = -VERTEX.z;
	// (nothing there but sky - at the far plane - when the puff is past it: no fading)
	if (scene_dist < fade_end * 0.98) {
		a *= clamp((scene_dist - puff_dist) / soft_range, 0.0, 1.0);
	}
	if (a < 0.01) {
		discard;
	}
	// ball normal in world space from the disc position (camera right / up / towards camera)
	// the puff's own axes (towards-camera = -fwd)
	vec3 cr = normalize(v_right);
	vec3 cu = normalize(v_up);
	vec3 cb = -normalize(v_fwd);
	float z = sqrt(max(0.0, 1.0 - min(r, 1.0) * min(r, 1.0)));
	vec3 nrm = normalize(cr * p.x - cu * p.y + cb * (z + 0.15) + (n - 0.5) * 0.6 * cu);
	vec3 sd = normalize(sun_dir);
	// wrap lighting: soft, never fully black on the far side
	float lit = pow(clamp(dot(nrm, sd) * 0.5 + 0.5, 0.0, 1.0), 1.8);
	// silver lining: thin edges glow when the sun is behind the cloud
	float towards_sun = max(dot(normalize(v_fwd), sd), 0.0);
	float rim = pow(towards_sun, 6.0) * (1.0 - z) * 1.2;
	// a little darker underneath (puffs below shade the bottom)
	float under = mix(0.55, 1.0, clamp(0.6 - p.y * 0.6, 0.0, 1.0));
	// its own billows shading each other (lumps of light and shade on the lit side)
	float billow = 0.82 + 0.36 * n;
	vec3 col = amb_col * (0.5 + 0.45 * under) + sun_col * (lit * under * billow + rim * 1.4);
	ALBEDO = col * v_bright;
	ALPHA = a;
}
