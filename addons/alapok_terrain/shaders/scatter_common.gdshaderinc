// Shared by scatter.gdshader (meshes, stand-ins) and scatter_card.gdshader (impostor cards):
// which instance shows where (TerrainScatter's rings and thinning), and the fog.
//
// Per instance INSTANCE_CUSTOM: r (its thinning value), sway phase, its ring, the canopy
// under it. Shown only in its own ring (0..ring, then ring * 2^(t-1)..ring * 2^t), near
// things up to mesh_distance, far ones (stand-ins, cards) from there to far_distance,
// thinning out as (mesh_distance / d)^thin_power by r: the same ones go first everywhere,
// and nothing pops where rings meet.

uniform bool far = false;
const float CROSS = 0.85;   // (meshes and far things cross over from mesh_distance x this)
uniform float mesh_distance = 256.0;
uniform float far_distance = 3000.0;
uniform float ring = 128.0;
uniform float thin_power = 2.0;
// the camera (global position) and its height above the ground (smoothed): set once a
// frame for every material (TerrainScatter adds them)
global uniform vec3 alapok_scatter_cam;
global uniform float alapok_scatter_cam_dy;
global uniform float alapok_scatter_zoom;   // (zoomed in: distances count as this much shorter)
uniform float sway = 0.15;
// a forest's canopy shells (terrain.gdshader) from here out: far trees with canopy under
// them give way to them as they come in
uniform float canopy_from = 256.0;
uniform bool shells_on = false;
// debug (developer panel): tint by what it is (meshes / cards)
uniform bool lod_colors = false;
// forced (developer panel): 0 as usual, 1 far things (cards / stand-ins) everywhere
uniform int force_far = 0;
// the terrain's fog (it fades its own surface: the Compatibility renderer's extra light
// passes aren't fogged)
uniform bool fog_on = false;
uniform bool fog_depth = false;
uniform float fog_density = 0.0;
uniform float fog_begin = 50000.0;
uniform float fog_end = 100000.0;

// Light through leaves from behind: the same for meshes' two-sided surfaces, cards and the
// canopy shells (terrain.gdshaderinc), so they look alike against the sun.
const float FOLIAGE_BACKLIGHT = 0.35;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// The colour the engine wants in ALBEDO: everything here is worked out in linear colour, but
// the Compatibility renderer takes ALBEDO as sRGB (it converts it to linear itself), so it's
// turned back there (OUTPUT_IS_SRGB); Forward+/Mobile take it linear as it is.
vec3 to_srgb(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

// Whether the instance at `origin` shows; d: its distance, keep: how many of its kind
// are left there (0..1).
bool scatter_visible(vec3 origin, vec4 custom, out float d, out float keep) {
	vec2 h = origin.xz - alapok_scatter_cam.xz;
	d = sqrt(dot(h, h) + alapok_scatter_cam_dy * alapok_scatter_cam_dy) * alapok_scatter_zoom;
	int t = int(custom.b + 0.5);
	float lo = t == 0 ? 0.0 : ring * exp2(float(t - 1));
	float hi = ring * exp2(float(t));
	bool show = d >= lo && d < hi;
	keep = 1.0;
	if (far) {
		keep = min(1.0, pow(mesh_distance / max(d, 1.0), thin_power));
		show = show && (d >= mesh_distance * CROSS || force_far == 1) && d < far_distance && custom.r < keep;
	} else {
		show = show && d < mesh_distance;
	}
	return show;
}

// How much of a shown thing is drawn (0..1, dithered in the fragment shader): mesh and far
// thing cross over from mesh_distance x CROSS to mesh_distance; a far thing about to be
// thinned out fades over the last quarter of its share; and out at far_distance.
float scatter_fade(float d, float keep, vec4 custom) {
	float x = smoothstep(mesh_distance * CROSS, mesh_distance, d);
	if (!far) {
		return 1.0 - x;
	}
	if (force_far == 1) {
		x = 1.0;
	}
	float thin = clamp((keep - custom.r) / max(keep * 0.25, 0.0001), 0.0, 1.0);
	return x * thin * (1.0 - smoothstep(far_distance * 0.85, far_distance, d));
}

// Whether this pixel of a thing drawn `fade` much is left out (a fixed screen pattern:
// the cheapest fade there is, no sorting, no blending).
bool scatter_dither_out(float fade, vec2 frag) {
	if (fade >= 0.999) {
		return false;
	}
	float n = fract(52.9829189 * fract(0.06711056 * frag.x + 0.00583715 * frag.y));
	return n >= fade;
}

// INSTANCE_CUSTOM.a packs the canopy under the thing (0..15) and the ground's normal there
// (x, z: 0..63 each): canopy + 16 * nx + 1024 * nz.
float scatter_canopy(vec4 custom) {
	return mod(custom.a, 16.0) / 15.0;
}

vec3 scatter_ground_normal(vec4 custom) {
	float nx = mod(floor(custom.a / 16.0), 64.0) / 63.0 * 2.0 - 1.0;
	float nz = floor(custom.a / 1024.0) / 63.0 * 2.0 - 1.0;
	return normalize(vec3(nx, sqrt(max(0.0, 1.0 - nx * nx - nz * nz)), nz));
}

// How much of a far forest the shells hold at distance d (terrain.gdshader: the same):
// coming in from SHELL_FROM x canopy_from (nearer, from the side, their slices show:
// the cards hold the forest until then).
const float SHELL_FROM = 2.0;
float shell_amount(float d) {
	float from_s = canopy_from * SHELL_FROM;
	return 1.0 - min(1.0, (from_s * from_s) / max(d * d, 1.0));
}

float scatter_fog(float dist) {
	if (!fog_on) {
		return 0.0;
	}
	return fog_depth ? smoothstep(fog_begin, fog_end, dist) : 1.0 - exp(-dist * fog_density);
}
