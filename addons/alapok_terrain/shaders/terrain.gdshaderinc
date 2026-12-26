// The terrain chunk shader's body (terrain.gdshader: the ground; terrain_shells.gdshader:
// the canopy shells, both sides drawn).

// Terrain chunk (alapok_terrain/terrain.gd): a prebuilt 16x16-quad mesh with the heights from
// the TerrainGenerator and modifiers. Each vertex also carries the next coarser level's height
// (UV2.x) and normal (UV = its x, z), and the chunk's cell size (UV2.y): the vertex shader
// slides onto those as the chunk nears its LOD range, and edges that meet a coarser chunk stay
// fully on the coarse shape (no cracks).
// Surface: COLOR = tint (rgb). The chunk's palette (CUSTOM3, the same on every vertex): 8
// texture layers, two per float (a + 256 b; 255 = empty), and each vertex's weights of them
// here and on the coarser level (CUSTOM1: slots 0..3, CUSTOM2: 4..7, fine + 256 x coarse,
// 0..255 each: morphed like the height). Ground, rock and snow are all just layers: where
// each lies (rock on steep ground, snow above the snow line) is decided when the chunk is
// built. Layers come from two texture arrays (TerrainTextureSet): A = albedo + height,
// B = roughness, normal y, -, normal x; per layer a tint and least roughness (layer_look).
// Per pixel: the three strongest layers, every one read the same way - from above, and on
// steep ground from the sides too; two sizes by distance; blended by their height maps up
// close (grass sinks between gravel stones). Up close: parallax and normal maps.

uniform vec3 origin_offset = vec3(0.0);  // world position of global zero (floating origin)
// cloud shadows (alapok_clouds via Terrain.set_cloud_shadows): the sun's ray from here up to
// the cloud layer, and the clouds' own coverage there (the same noise table)
uniform float cloud_shadow = 0.0;        // how much darker under a cloud (0: none)
uniform float cloud_thresh = 0.55;       // coverage where clouds start
uniform float cloud_height = 2200.0;     // their height (world y)
uniform vec3 sun_dir = vec3(0.3, 0.8, -0.5);   // towards the sun
uniform bool flat_clouds = false;        // the flat kind: its warped, frayed edges
uniform vec3 lod_cam = vec3(0.0);        // LOD centre (global: the camera when the chunks were chosen)
uniform vec4 fine_spots[8];              // places kept detailed from afar (xyz global, w: as if seen from w m; terrain.gd)
uniform int fine_count = 0;
uniform float range_cells = 48.0;        // a level's LOD range in its own cells
uniform float range_far_cells = 48.0;    // the same for levels from range_far_level on
uniform float range_far_level = 6.0;     // (as with 16-cell chunks)
uniform int node_edges = 0;              // bits 0-3: coarser neighbour (-x,+x,-z,+z), 4-7: finer
// Fine detail uses coordinates that repeat every 4096 m: v_local + detail_off, where
// detail_off = the origin offset wrapped to 0..4096 (in 64-bit on the CPU). 32-bit floats far
// out can't hold centimetre detail: it shimmered.
uniform vec2 detail_off = vec2(0.0);
uniform float detail_strength = 1.0;
// The world's fog, so the ground fades its own surface with it: the Compatibility renderer
// adds shadowed lights in extra passes that the fog doesn't cover.
uniform bool fog_on = false;
uniform bool fog_depth = false;
uniform float fog_density = 0.0;
uniform float fog_begin = 50000.0;
uniform float fog_end = 100000.0;
// Shading noise: a 256x256 table of random bytes (from the seed), one filtered read per sample.
uniform sampler2D noise_tab : filter_linear, repeat_enable;
// Surface textures (TerrainTextureSet), one array layer per surface.
// (albedo is sRGB: converted in albedo_of(); the sum goes back to sRGB on Compatibility, to_srgb())
uniform sampler2DArray tex_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ground_specular = 0.2;   // (dry ground: little sheen; 0.5 glared on the sand)
uniform vec4 layer_look[32];   // per layer: tint (rgb, x the albedo), least roughness
uniform vec4 layer_info[32];   // per layer: m per tile, normal map strength, parallax depth (m), shades (TerrainTextureLayer.shades)

// Forests seen from far (TerrainScatter): CUSTOM0.a = how much canopy covers the ground here
// and on the coarser level (0..255 each: fine + 256 * coarse; morphed like the height).
// Where the scattered trees thin out (as (canopy_from / d)^2) the ground takes the canopy's
// colour with a lumpy crown pattern, and far chunks (from Terrain.SHELL_LEVEL) draw the
// canopy again as shells above it, up to canopy_height: layers cut to the same crowns,
// fuller low down, so a forest seen from a mountain, or on a mountain from below, has
// crowns standing up with depth between them. CUSTOM3.w / 65536: the shell's layer (0: the
// ground itself).
uniform bool canopy_on = false;
uniform vec3 canopy_color : source_color = vec3(0.1, 0.18, 0.08);
uniform float canopy_from = 256.0;
uniform float canopy_height = 12.0;
uniform float shell_count = 8.0;   // (Terrain.SHELLS)
uniform float crown_size = 5.0;    // m: a tree top in the shells
// Grass (TerrainGrass draws its clumps near): its shells on the chunks where there's no canopy,
// CUSTOM0.a / 65536 = grass here and on the coarser level (0..15 each: fine + 16 * coarse).
// Coming in where the clumps thin out (grass_from..grass_to), gone by grass_end; blades cut by
// a noise, melting into an even sward where they'd be under a pixel.
uniform bool grass_on = false;
uniform float grass_height = 0.5;
uniform float grass_from = 24.0;
uniform float grass_to = 40.0;
uniform float grass_end = 1200.0;
const float GRASS_FOOT = 0.45;   // darker down among the blades, lighter at the tips (the clumps too)
const float GRASS_TIP = 1.35;
const vec3 GRASS_TIP_TINT = vec3(1.08, 1.06, 0.82);   // (the tips catch the light: a little yellower)
// debug (developer panel): each level its colour, the shells yellow
uniform bool lod_colors = false;
uniform int grid_m = 16;   // Terrain.grid_m: cells per chunk side
uniform bool shell_test = false;   // developer test: one shell layer, SHELL_TEST_UP above the ground
const float SHELL_TEST_UP = 2000.0;
uniform bool chunk_colors = false;   // developer: every chunk its own tint (where they are)
// Far off, apart from what one camera's depth can tell (developer panel, World):
// the shells stand shell_lift m higher at 10 km past shell_lift_from (m), growing as
// (past / 10 km)^shell_lift_curve. The ground is pushed straight down, nothing else:
// ground_sink_mode 0 by its distance from the camera - ground_sink m at 10 km past
// ground_sink_from_dist (m), as (past / 10 km)^ground_sink_curve; 1 by its chunk's level -
// ground_sink x (levels past ground_sink_from, as with 16-cell chunks)^ground_sink_curve, the
// whole chunk the same (where levels meet a slit can show; a chunk drops as it changes level).
uniform float shell_lift = 120.0;
uniform float shell_lift_from = 2000.0;
uniform float shell_lift_curve = 1.0;
uniform float ground_sink = 0.0;
uniform int ground_sink_mode = 0;
uniform float ground_sink_from_dist = 4000.0;
uniform float ground_sink_from = 6.0;
uniform float ground_sink_curve = 1.5;
uniform float shell_distance = 20000.0;   // m: shells up to here (Terrain.shell_distance)
const float SHELL_SKIM = 0.05;         // skimming across it under this (cos of the angle): thinning out
const float SHELL_GROW = 5.0;          // Terrain.SHELL_GROW: far shells stand up to this much taller
const float SHELL_HALF = 6000.0;      // m: past this every other shell layer (a chunk's middle)
const float SHELL_QUARTER = 16000.0;  // m: past this every fourth
const float SHELL_STACK_PX = 8.0;     // the canopy's layers stand at least this many pixels tall
const float SHELL_STACK_MAX = 0.2;    // ... but at most this x their chunk's width (Terrain: its bounds)
const float CROWN_PX = 4.5;           // tree tops at least this many pixels wide (further: bigger cells)
const float GRASS_STACK_PX = 4.0;     // grass's layers at least this many pixels tall
const float BLADE_PX = 2.5;           // grass blades at least this many pixels wide
// TerrainScatter's camera: its trees measure distance as across the ground plus the camera's
// height above the ground, zoomed - the shells and the far canopy that stand in for them go
// by the same, or a forest seen from high above a valley drops its trees before its canopy
// comes (and the other way)
global uniform vec3 alapok_scatter_cam;
global uniform float alapok_scatter_cam_dy;
global uniform float alapok_scatter_zoom;
uniform float view_zoom = 1.0;   // zoomed in: the shells come in as if this much closer (TerrainScatter's cards too)

// far detail (far_detail 0..1): from FAR_FROM out the ground's layers at FAR_STEP x, then
// FAR_STEP^2 x, FAR_STEP^3 x their size (two at a time); their normal maps to FAR_NORMAL_END
uniform float far_detail = 1.0;
const float FAR_STEP = 8.0;
const float FAR_FROM = 75.0;
const float FAR_NORMAL_END = 12000.0;
const float PARALLAX_END = 35.0;   // m: parallax up to here
const float NORMAL_END = 400.0;    // m: normal maps up to here

varying vec2 v_local;
varying vec3 v_world;
varying vec3 v_nrm;
varying vec4 v_ground;
varying float v_canopy;
varying float v_grass;
varying float v_shell;   // 0: the ground, else the shell's height in the canopy (0..1]
varying float v_stack_px;   // shells: how many pixels tall their whole stack stands here
varying flat float v_cell;   // the chunk's cell size (m): its level
varying flat vec2 v_chunk;   // the chunk's corner (world x / z): chunk_colors
varying vec4 v_w0;
varying vec4 v_w1;
varying flat ivec4 v_pal0;
varying flat ivec4 v_pal1;

float tn(vec2 p, int k) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(float((k * 37 + 11) & 255), float((k * 91 + 47) & 255));
	return texture(noise_tab, (mod(i + o, 256.0) + f + 0.5) / 256.0).r;
}

// tn at `base` m, but never finer than ~4 pixels (foot: the ground a pixel covers, m): where
// it would be, the same noise at a coarser octave, two blended (as the grass blades do), so
// the shells' cut edges never sparkle as the view moves - a pattern finer than a pixel lands
// on a different part of itself every frame. off: an offset in noise units (per layer).
float tn_band(vec2 p, float base, float foot, vec2 off, int k) {
	float o = max(0.0, log2(4.0 * foot / base));
	float oi = floor(o);
	float of = o - oi;
	float s = base * exp2(oi);
	float v = mix(tn(p / s + off, k), tn(p / (s * 2.0) + off, k), of);
	return (v - 0.5) * (1.0 + 0.9 * sin(3.1416 * of)) + 0.5;   // (the blend's contrast back)
}

// Grass's variety at a world place (its shells; TerrainGrass's clumps the same): x unused,
// y dry (yellower), z patches (4 m), w drifts (15 m) - taller and lighter, shorter and darker.
vec4 grass_kind(vec2 wp) {
	return vec4(0.0, smoothstep(0.55, 0.85, tn(wp / 23.0, 120)), tn(wp / 4.0, 118), tn(wp / 15.0, 119));
}

vec3 grass_tone(vec4 k) {
	return (0.75 + 0.5 * k.w) * (0.8 + 0.4 * k.z) * mix(vec3(1.0), vec3(1.15, 1.08, 0.7), k.y * 0.7);
}

uint hash_u(ivec2 c) {
	uint h = uint(c.x) * 0x8da6b343u ^ uint(c.y) * 0xd8163841u;
	h ^= h >> 13u;
	h *= 0x5bd1e995u;
	h ^= h >> 15u;
	return h;
}

// The tallest tree top over a world place in cells of `size` m (each cell a tree, present by
// dens, at a random point, random height and radius): its height 0..1, the slope out from its
// middle (dv) and its own shade (tint). oct: which size (its own trees).
float crown_top(vec2 wxz, float size, int oct, float dens, out vec2 dv, out float tint) {
	vec2 g = wxz / size;
	vec2 ip = floor(g);
	vec2 f = g - ip;
	float top = 0.0;
	dv = vec2(0.0);
	tint = 1.0;
	for (int oz = -1; oz <= 1; oz++) {
		for (int ox = -1; ox <= 1; ox++) {
			vec2 o = vec2(float(ox), float(oz));
			uint h = hash_u(ivec2(ip + o) + ivec2(oct * 7919, oct * 3571));
			vec4 r = vec4(float(h & 255u), float((h >> 8u) & 255u), float((h >> 16u) & 255u), float(h >> 24u)) / 255.0;
			if (r.z > dens * 1.3) {
				continue;   // (no tree in this cell)
			}
			vec2 c = o + 0.2 + 0.6 * r.xy;
			float radius = 0.6 + 0.35 * r.w;
			float t = (0.6 + 0.4 * r.w) * (1.0 - length(f - c) / radius);
			if (t > top) {
				top = t;
				dv = (f - c) / radius;
				tint = 0.8 + 0.4 * r.x;
			}
		}
	}
	return top;
}

// how much of a far forest the shells hold at distance d (TerrainScatter's cards give way
// to them by the same): coming in from SHELL_FROM x canopy_from (nearer, from the side, their slices show:
// the cards hold the forest until then)
const float SHELL_FROM = 2.0;
float shell_amount(float d) {
	float from_s = canopy_from * SHELL_FROM;
	return 1.0 - min(1.0, (from_s * from_s) / max(d * d, 1.0));
}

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

vec3 albedo_of(vec4 a) {
	vec3 c = a.rgb;
	return c * c * (c * 0.305306 + 0.682171) + c * 0.012522;   // (sRGB to linear, cheap fit)
}

vec2 normal_of(vec4 b) {
	return b.ag * 2.0 - 1.0;
}

// Keeps the two strongest layers of one role: ids (x first), weights.
void keep(int layer, float w, inout ivec2 ids, inout vec2 ws) {
	if (w > ws.x) {
		ids = ivec2(layer, ids.x);
		ws = vec2(w, ws.x);
	} else if (w > ws.y) {
		ids.y = layer;
		ws.y = w;
	}
}

// Keeps the three strongest layers: ids (x first), weights (255: an empty palette slot).
void keep3(int layer, float w, inout ivec3 ids, inout vec3 ws) {
	if (layer >= 255) {
		return;
	}
	if (w > ws.x) {
		ids = ivec3(layer, ids.x, ids.y);
		ws = vec3(w, ws.x, ws.y);
	} else if (w > ws.y) {
		ids = ivec3(ids.x, layer, ids.y);
		ws = vec3(ws.x, w, ws.y);
	} else if (w > ws.z) {
		ids.z = layer;
		ws.z = w;
	}
}

// The chunk's palette at this pixel: its three strongest layers and their weights (adding
// up to 1).
void strongest(ivec4 p0, ivec4 p1, vec4 w0, vec4 w1, out ivec3 ids, out vec3 ws) {
	ids = ivec3(0);
	ws = vec3(0.0);
	w0 = max(w0, vec4(0.0));
	w1 = max(w1, vec4(0.0));
	keep3(p0.x, w0.x, ids, ws);
	keep3(p0.y, w0.y, ids, ws);
	keep3(p0.z, w0.z, ids, ws);
	keep3(p0.w, w0.w, ids, ws);
	keep3(p1.x, w1.x, ids, ws);
	keep3(p1.y, w1.y, ids, ws);
	keep3(p1.z, w1.z, ids, ws);
	keep3(p1.w, w1.w, ids, ws);
	ws /= max(ws.x + ws.y + ws.z, 0.0001);
}

void vertex() {
	vec3 wl = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float node_cell = UV2.y;
	// geomorph: towards the coarser level's shape over the last part of this level's range
	float lv16 = round(log2(node_cell * float(grid_m) / 40.0));
	float r = (lv16 >= range_far_level ? range_far_cells : range_cells) * node_cell;
	float d = length(wl - lod_cam);   // (3D: the same measure the chunks were chosen by)
	for (int k = 0; k < fine_count; k++) {   // (and the fine spots, as terrain.gd's _node_dist)
		d = min(d, length(wl - fine_spots[k].xyz) + fine_spots[k].w);
	}
	float m = clamp((d - 0.65 * r) / (0.3 * r), 0.0, 1.0);
	vec2 g = VERTEX.xz / node_cell;
	ivec2 gi = ivec2(round(g));
	int n = grid_m;   // (cells per chunk side)
	int edge = gi.x == 0 ? 0 : (gi.x == n ? 1 : (gi.y == 0 ? 2 : (gi.y == n ? 3 : -1)));
	// (only vertices really on the chunk's border: hole patches have vertices anywhere)
	bool on_x = abs(g.x - float(gi.x)) < 0.001;
	bool on_z = abs(g.y - float(gi.y)) < 0.001;
	if (edge >= 0 && ((edge < 2 && on_x) || (edge >= 2 && on_z))) {
		if ((node_edges & (1 << edge)) != 0) {
			m = 1.0;          // coarser neighbour: match its edge exactly
		} else if ((node_edges & (16 << edge)) != 0) {
			m = 0.0;          // finer neighbour: it matches ours
		}
	}
	float h = mix(VERTEX.y, UV2.x, m);
	float sunk = 0.0;   // (how far the ground sank: snow, canopy and colours go by the real height)
	if (ground_sink > 0.0) {
		if (ground_sink_mode == 0) {
			float de = length((MODELVIEW_MATRIX * vec4(VERTEX.x, h, VERTEX.z, 1.0)).xyz);
			sunk = ground_sink * pow(max(de - ground_sink_from_dist, 0.0) / 10000.0, ground_sink_curve);
		} else {
			// (the chunk's level as with 16-cell chunks: the same distances whatever the grid)
			float lv = log2(node_cell * float(grid_m) / 40.0);
			sunk = ground_sink * pow(max(lv - ground_sink_from, 0.0), ground_sink_curve);
		}
		h -= sunk;
	}
	float h_ground = h;   // (shell_test)
	v_cell = node_cell;
	v_chunk = MODEL_MATRIX[3].xz + origin_offset.xz;
	float layer = floor(CUSTOM3.w / 65536.0);
	v_shell = layer / shell_count;
	v_canopy = 0.0;
	v_grass = 0.0;
	v_stack_px = 100.0;
	float pk_all = floor(CUSTOM0.a + 0.5);
	float g_pk = floor(pk_all / 65536.0);
	if (grass_on && g_pk > 0.5) {
		float g_hi = floor(g_pk / 16.0);
		v_grass = mix(g_pk - g_hi * 16.0, g_hi, m) / 15.0;
	}
	if (canopy_on && pk_all - g_pk * 65536.0 > 0.5) {
		float pk = pk_all - g_pk * 65536.0;
		float c_hi = floor(pk / 256.0);
		float can = mix(pk - c_hi * 256.0, c_hi, m) / 255.0;
		if (layer > 0.0) {
			// (none above the snow line: in the canopy value, Terrain)
			// (taller far away - up to Terrain.SHELL_GROW = 5 x: a canopy that thin was a sliver
			// that came and went, and fought the ground for depth)
			float grow = 1.0 + clamp((length(wl - lod_cam) - 1000.0) / 3000.0, 0.0, 4.0);
			// and at least SHELL_STACK_PX pixels tall as seen from here, so far off it's still
			// a canopy of trees, not a colour (bounded by the chunk's box: Terrain)
			vec3 ve = (MODELVIEW_MATRIX * vec4(VERTEX.x, h, VERTEX.z, 1.0)).xyz;
			float pix = length(ve) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
			float stack = canopy_height * grow;
			stack = max(stack, min(SHELL_STACK_PX * pix, node_cell * float(grid_m) * SHELL_STACK_MAX));
			// (only where there is canopy: a vertex with none here - only on its coarser
			// level - stood up as a wall into the grass next to it)
			float lift = shell_lift * pow(max(length(ve) - shell_lift_from, 0.0) / 10000.0, shell_lift_curve);
			h += (stack * v_shell + lift) * smoothstep(0.0, 0.02, can);
			v_stack_px = stack / max(pix, 1e-4);
		}
		v_canopy = can;
	}
	if (layer > 0.0 && v_canopy < 0.001 && v_grass > 0.0) {
		// (grass: a little under the clumps' height where it takes over from them - taller, the
		// gaps between its layers showed - and up to 3 x by ~500 m (Terrain.GRASS_GROW), or it'd
		// be under a pixel)
		float grow = 0.8 + clamp((length(wl - lod_cam) - 40.0) / 200.0, 0.0, 2.2);
		// and at least GRASS_STACK_PX pixels tall as seen from here (as the canopy)
		vec3 ve = (MODELVIEW_MATRIX * vec4(VERTEX.x, h, VERTEX.z, 1.0)).xyz;
		float pix = length(ve) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float stack = max(grass_height * grow, min(GRASS_STACK_PX * pix, node_cell * float(grid_m) * SHELL_STACK_MAX));
		float lift = shell_lift * pow(max(length(ve) - shell_lift_from, 0.0) / 10000.0, shell_lift_curve);
		h += stack * v_shell + lift;
		v_stack_px = stack / max(pix, 1e-4);
	}
	bool shell_gone = false;
	if (layer > 0.0) {
		// a whole chunk's shells go together past shell_distance (none stretched)
		float size = node_cell * float(grid_m);
		vec3 mid = MODEL_MATRIX[3].xyz + vec3(size * 0.5, 0.0, size * 0.5);
		float dm = length(mid.xz - lod_cam.xz) - size * 0.7;
		shell_gone = dm > shell_distance;
		// fewer layers far away, every other one going first (far off a canopy is seen
		// from the side and small: the layers left keep its height and its look, coarser)
		int li = int(layer + 0.5);
		if (dm > SHELL_HALF && li % 2 == 1) {
			shell_gone = true;
		}
		if (dm > SHELL_QUARTER && li % 4 != 0) {
			shell_gone = true;
		}
	}
	if (shell_test && layer > 0.0) {
		// developer test: only the top layer, SHELL_TEST_UP above the ground (far from its
		// depth) - does the canopy still flicker away from the ground?
		if (int(layer + 0.5) != int(shell_count + 0.5)) {
			shell_gone = true;
		}
		h = h_ground + SHELL_TEST_UP;
	}
	vec3 cn = vec3(UV.x, sqrt(max(0.0, 1.0 - dot(UV, UV))), UV.y);
	v_nrm = normalize(mix(NORMAL, cn, m));
	NORMAL = v_nrm;
	VERTEX.y = h;
	wl.y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	v_local = wl.xz;
	v_world = wl + origin_offset;
	v_world.y += sunk;
	v_ground = vec4(to_linear(COLOR.rgb), 1.0);

	// the weights here and on the coarser level, morphed like the height (a vertex on a
	// border with a coarser chunk: wholly its, as there)
	vec4 c1 = floor(CUSTOM1 / 256.0);
	vec4 c2 = floor(CUSTOM2 / 256.0);
	v_w0 = mix(CUSTOM1 - c1 * 256.0, c1, m) / 255.0;
	v_w1 = mix(CUSTOM2 - c2 * 256.0, c2, m) / 255.0;
	ivec4 p = ivec4(round(CUSTOM3));
	v_pal0 = ivec4(p.x & 255, p.x >> 8, p.y & 255, p.y >> 8);
	v_pal1 = ivec4(p.z & 255, p.z >> 8, p.w & 255, (p.w >> 8) & 255);
	if (shell_gone) {
		VERTEX = vec3(0.0);
	}
}

// A ground-style layer (planar, x / z): albedo, roughness, normal (tangent: x, -z), height.
// A ground-style layer (planar, x / z) at sc x its size: albedo, roughness, normal (tangent:
// x, -z), height. gx / gy: wd's screen derivatives (the mip level, the same however the
// scale changes from pixel to pixel).
void layer_top(int i, vec2 wd, vec2 off, bool detailed, float sc, vec2 gx, vec2 gy, out vec3 alb,
		out float rough, out vec2 nt, out float hgt) {
	float s = layer_info[i].x * sc;
	vec3 uv = vec3((wd + off) / s, float(i));
	vec4 a = textureGrad(tex_a, uv, gx / s, gy / s);
	alb = albedo_of(a);
	hgt = a.a;
	nt = vec2(0.0);
	vec4 b = textureGrad(tex_b, uv, gx / s, gy / s);
	rough = b.r;
	if (detailed) {
		nt = normal_of(b) * layer_info[i].y;
	}
}

// A rock layer, projected from the three sides (bw: their weights): albedo, roughness and
// world normal.
void layer_rock(int i, vec3 nw, vec3 bw, vec2 wd, float wy, bool detailed, float sc, out vec3 ra,
		out float rr, out vec3 n_rock) {
	float s = layer_info[i].x * sc;
	ra = vec3(0.0);
	rr = 0.0;
	vec3 tx = vec3(0.0);
	vec3 ty = vec3(0.0);
	vec3 tz = vec3(0.0);
	if (bw.x > 0.02) {
		vec3 uv = vec3(vec2(wd.y, wy) / s, float(i));
		vec4 b = texture(tex_b, uv);
		ra += albedo_of(texture(tex_a, uv)) * bw.x;
		rr += b.r * bw.x;
		if (detailed) {
			tx = vec3(normal_of(b) * layer_info[i].y + nw.zy, nw.x);
		}
	}
	if (bw.y > 0.02) {
		vec3 uv = vec3(wd / s, float(i));
		vec4 b = texture(tex_b, uv);
		ra += albedo_of(texture(tex_a, uv)) * bw.y;
		rr += b.r * bw.y;
		if (detailed) {
			ty = vec3(normal_of(b) * layer_info[i].y + nw.xz, nw.y);
		}
	}
	if (bw.z > 0.02) {
		vec3 uv = vec3(vec2(wd.x, wy) / s, float(i));
		vec4 b = texture(tex_b, uv);
		ra += albedo_of(texture(tex_a, uv)) * bw.z;
		rr += b.r * bw.z;
		if (detailed) {
			tz = vec3(normal_of(b) * layer_info[i].y + nw.xy, nw.z);
		}
	}
	n_rock = tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z;
	n_rock = (detailed && dot(n_rock, n_rock) > 0.25) ? normalize(n_rock) : nw;
}

// Every layer the same way by distance (ground, rock and snow alike): read at the band's
// size (sa) and, as the next size (sb) comes in, blended into it by wb - never a hard step.
// ns_a / ns_b: how strong the normals are at either size.
void layer_banded(int i, vec2 wd, vec2 off, bool want_n, bool far_n, float sa, float sb, float wb,
		float ns_a, float ns_b, vec2 gx, vec2 gy, out vec3 alb, out float rough, out vec2 nt,
		out float hgt) {
	layer_top(i, wd, off, want_n, sa, gx, gy, alb, rough, nt, hgt);
	nt *= ns_a;
	if (wb > 0.001) {
		vec3 fa; float fr; vec2 fn; float fh;
		layer_top(i, wd, vec2(0.0), far_n, sb, gx, gy, fa, fr, fn, fh);
		alb = mix(alb, fa, wb);
		rough = mix(rough, fr, wb);
		nt = mix(nt, fn * ns_b, wb);
	}
}

void rock_banded(int i, vec3 nw, vec3 bw, vec2 wd, float wy, bool want_n, bool far_n, float sa,
		float sb, float wb, out vec3 ra, out float rr, out vec3 n_rock) {
	layer_rock(i, nw, bw, wd, wy, want_n, sa, ra, rr, n_rock);
	if (wb > 0.001) {
		vec3 fa; float fr; vec3 fn;
		layer_rock(i, nw, bw, wd, wy, far_n, sb, fa, fr, fn);
		ra = mix(ra, fa, wb);
		rr = mix(rr, fr, wb);
		n_rock = normalize(mix(n_rock, fn, wb));
	}
}

// TerrainTextureLayer.shades: a desert's sand in large soft patches of colour - pale cream,
// ochre / orange, reddish, now and then darker brownish stretches (about 30-300 m, warped,
// flowing into each other), and faint mottling a few metres across (creature-forest's
// desert_tint). An exact integer hash: sin() hashes round differently per cell on big
// coordinates and drew straight lines along the cells' edges. p: the real world position.
float dt_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(40000, 40000));
	q = q * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n) * (1.0 / 4294967295.0);
}

float dt_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(dt_hash(i), dt_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(dt_hash(i + vec2(0.0, 1.0)), dt_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// (pa as it is: a mod(pa, 65536) here jumped from 65535 to 0 where x or z crossed zero - the
// patches on either side of those two lines didn't match, a straight seam along them, one
// side darker / redder: the user's two-coloured sand, with the line running to the horizon.
// The integer hash takes negative cells; floats keep the 7 m mottling exact far beyond
// any drive.)
vec3 desert_shades(vec2 pa, float k) {
	vec2 q = mat2(vec2(0.83, -0.56), vec2(0.56, 0.83)) * pa + vec2(5123.0, -2711.0);
	q += vec2(dt_noise(q / 120.0 + vec2(1.3, 7.7)), dt_noise(q / 120.0 + vec2(9.1, 2.4))) * 70.0 - 35.0;
	float n1 = dt_noise(q / 260.0) * 0.6 + dt_noise(q / 95.0) * 0.28 + dt_noise(q / 33.0) * 0.12;
	float n2 = dt_noise(q / 180.0 + vec2(17.3, 4.1)) * 0.7 + dt_noise(q / 61.0 + vec2(3.7, 9.2)) * 0.3;
	float n3 = dt_noise(q / 140.0 + vec2(-8.1, 21.7)) * 0.75 + dt_noise(q / 47.0 - vec2(5.5, 1.3)) * 0.25;
	vec3 cream = vec3(1.10, 1.06, 0.98);
	vec3 ochre = vec3(1.05, 0.89, 0.66);
	vec3 red = vec3(1.00, 0.77, 0.59);
	vec3 umber = vec3(0.80, 0.70, 0.56);
	vec3 t = mix(cream, ochre, smoothstep(0.3, 0.72, n1));
	t = mix(t, red, smoothstep(0.55, 0.82, n2) * 0.85);
	t = mix(t, umber, smoothstep(0.62, 0.85, n3) * 0.6);
	t *= 0.96 + 0.08 * dt_noise(q / 7.0 + vec2(4.2, 1.9));
	return mix(vec3(1.0), t, k);
}

// One layer, read the same way whatever it is: from above (two sizes by distance, parallax
// near) and, as the ground gets steep, from the sides too (cliffs don't stretch); its tint
// and least roughness (layer_look). bw: the three projections' weights (x, top, z). Albedo,
// roughness, world normal, height (from above).
// sgx / sgy: the side projection's screen derivatives (worked out once, outside any branch).
void layer_read(int i, vec3 nw, vec3 bw, vec2 wd, float wy, vec2 off, bool want_n, bool far_n,
		float sa, float sb, float wb, float ns_a, float ns_b, vec2 gx, vec2 gy, vec2 sgx, vec2 sgy,
		out vec3 alb, out float rough, out vec3 n_out, out float hgt) {
	alb = vec3(0.0);
	rough = 0.0;
	hgt = 0.5;
	vec3 n_acc = vec3(0.0);
	if (bw.y > 0.02) {
		vec3 a; float r; vec2 nt; float hh;
		layer_banded(i, wd, off, want_n, far_n, sa, sb, wb, ns_a, ns_b, gx, gy, a, r, nt, hh);
		alb += a * bw.y;
		rough += r * bw.y;
		hgt = hh;
		n_acc += normalize(vec3(nw.x + nt.x, nw.y, nw.z - nt.y)) * bw.y;
	}
	float side = bw.x + bw.z;
	if (side > 0.02) {
		// from the side that faces the ground more (one read, at the nearer size: cheap)
		bool along_x = bw.x > bw.z;
		vec2 suv = along_x ? vec2(wd.y, wy) : vec2(wd.x, wy);
		float ss = layer_info[i].x * mix(sa, sb, step(0.5, wb));
		vec3 uv = vec3(suv / ss, float(i));
		vec4 b = textureGrad(tex_b, uv, sgx / ss, sgy / ss);
		alb += albedo_of(textureGrad(tex_a, uv, sgx / ss, sgy / ss)) * side;
		rough += b.r * side;
		vec3 ns = nw;
		if (want_n) {
			vec2 tn2 = normal_of(b) * layer_info[i].y;
			ns = along_x ? normalize(vec3(nw.x, nw.y + tn2.y, nw.z + tn2.x)) : normalize(vec3(nw.x + tn2.x, nw.y + tn2.y, nw.z));
		}
		n_acc += ns * side;
	}
	n_out = dot(n_acc, n_acc) > 0.0001 ? normalize(n_acc) : nw;
	vec4 lk = layer_look[i];
	alb *= lk.rgb;
	rough = max(rough, lk.w);
}

// MUST match Clouds.coverage() (alapok_clouds)
float cloud_coverage(vec2 w) {
	float f = (tn(w / 6000.0, 101) * 0.5 + tn(w / 3000.0, 102) * 0.25 + tn(w / 1500.0, 103) * 0.125
			+ tn(w / 750.0, 104) * 0.0625) / 0.9375;
	return f * 0.65 + tn(w / 1500.0, 105) * 0.35;
}

// 1 in the open, darker under a cloud
float cloud_shade(vec3 wpos) {
	if (cloud_shadow <= 0.0 || sun_dir.y < 0.03) {
		return 1.0;
	}
	vec3 sd = normalize(sun_dir);
	vec2 sp = wpos.xz + sd.xz / sd.y * (cloud_height - wpos.y);
	float c = 0.0;
	if (flat_clouds) {
		// the same shape cloud_flat.gdshader draws
		vec2 warp = vec2(tn(sp / 2200.0, 201), tn(sp / 2200.0, 203)) - 0.5;
		c = cloud_coverage(sp + warp * 700.0);
		c += (tn(sp / 380.0, 205) * 0.6 + tn(sp / 140.0, 207) * 0.4 - 0.5) * 0.16;
	} else {
		c = cloud_coverage(sp);
	}
	return 1.0 - cloud_shadow * smoothstep(cloud_thresh - 0.02, cloud_thresh + 0.14, c);
}

// Lakes (Terrain.lakes): the ground round one - brown and wet along the shore, the waves running up
// it (the water's own shader keeps the same time: shore_swash), light dancing on the bed.
uniform int lake_count = 0;
uniform vec4 lake_at[3];   // world x, the water's level, world z, how far the water reaches (m)
#include "res://addons/alapok_terrain/shaders/rain_soak.gdshaderinc"
#include "res://addons/alapok_terrain/shaders/shore_swash.gdshaderinc"
#include "res://addons/alapok_terrain/shaders/water_caustics.gdshaderinc"

void lake_ground(vec3 w, float dist, inout vec3 col, inout float rough, inout float spec, inout vec3 nrm) {
	for (int i = 0; i < lake_count; i++) {
		vec4 lk = lake_at[i];
		vec2 pa = w.xz - lk.xz;
		float edge = 1.0 - smoothstep(lk.w, lk.w + 9.0, length(pa));
		float y = w.y - lk.y;
		if (edge <= 0.0 || y > 1.4) {
			continue;
		}
		float n = tn(pa / 3.7, 131) * 0.6 + tn(pa / 0.9, 132) * 0.4;
		// (mud: from under the water up to a hand or two over it, its edge ragged)
		float mud = (1.0 - smoothstep(0.1, 0.5, y + (n - 0.5) * 0.35)) * edge;
		float lum = dot(col, vec3(0.333));
		col = mix(col, vec3(0.105, 0.075, 0.042) * clamp(lum / 0.22, 0.55, 1.5), mud * 0.85);
		rough = mix(rough, 0.72, mud);
		spec = mix(spec, 0.4, mud);
		if (y > -0.08 && y < 0.3 && dist < 120.0) {
			float film; float lip; float wet; float fresh;
			shore_swash(pa, y, TIME, film, lip, wet, fresh);
			wet *= edge;
			film *= edge;
			fresh *= edge;
			col *= mix(vec3(1.0), vec3(0.6, 0.5, 0.38), wet);
			col *= mix(vec3(1.0), vec3(0.8, 0.9, 0.9), film);
			float fz = sw_noise(pa * 2.6 + vec2(TIME * 0.35, -TIME * 0.2)) * 0.6 + sw_noise(pa * 7.0 - vec2(0.0, TIME * 0.5)) * 0.4;
			float foam = clamp(lip * edge * smoothstep(0.3, 0.6, fz) + film * smoothstep(0.68, 0.85, fz) * 0.45, 0.0, 1.0);
			col = mix(col, vec3(0.8, 0.82, 0.8), foam);
			rough = mix(rough, 0.55, wet);
			rough = mix(rough, 0.25, fresh);
			rough = mix(rough, 0.05, film * (1.0 - foam));
			spec = mix(spec, 0.5, max(film * (1.0 - foam), fresh * 0.6));
			nrm = normalize(mix(nrm, vec3(0.0, 1.0, 0.0), film * 0.85));
		}
		if (y < -0.02) {
			float ck = exp(y * 0.45) * smoothstep(0.05, 0.5, -y) * (1.0 - smoothstep(25.0, 90.0, dist));
			if (ck > 0.003) {
				col *= 1.0 + water_caustics(pa, TIME) * 0.65 * ck;
			}
		}
	}
}

void fragment() {
	vec2 wp = v_world.xz;                 // real world position (large scales only)
	float shade = cloud_shade(v_world);
	vec2 wd = v_local + detail_off;       // small, precise, 4096 m periodic (fine detail)
	vec3 nw = normalize(v_nrm);
	float slope = 1.0 - clamp(nw.y, 0.0, 1.0);
	float dist = length(VERTEX);
	// The ground one pixel covers here (m), for the shells' detail: from the distance, the zoom
	// and the angle the ground is seen at - about what length(fwidth(xz)) gives, but that also
	// changes when the view only turns (a pixel's footprint shifts across the screen), and the
	// shells' patches flipped on and off with it: a broad patch near a layer's height took the
	// whole patch with it. This changes only as the camera moves, and slowly.
	vec3 eye_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float seen = max(abs(dot(eye_w, nw)), 0.1);
	float foot = dist * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y) * sqrt(1.0 + 1.0 / (seen * seen));
	float fog = 0.0;
	if (fog_on) {
		fog = fog_depth ? smoothstep(fog_begin, fog_end, dist) : 1.0 - exp(-dist * fog_density);
	}
	float n3 = tn(wp / 400.0, 93);

	if (v_shell > 0.0 && v_canopy < 0.001) {
		// ---- a grass shell: blades cut by a fine noise (taller in tufts), whole tufts gone
		// where the grass is thinner; where a blade would be under a pixel they melt into an
		// even sward (patches a little taller and shorter), nothing that shimmers
		vec3 vds = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		// (skimming across it: thinning out through its own pattern - a hard cut by the angle
		// took whole flat stretches with it at once, seen at nearly one angle)
		float cover = v_grass * smoothstep(grass_from, grass_to, dist)
				* (1.0 - smoothstep(grass_end * 0.7, grass_end, dist)) * smoothstep(0.7, 0.85, nw.y)
				* smoothstep(SHELL_SKIM * 0.25, SHELL_SKIM, dot(vds, nw));
		if (cover < 0.02) {
			discard;
		}
		// Its shape at four sizes, each melting into its mean where it would be under a pixel
		// (so far off there's still something: tufts, then patches, then drifts of taller and
		// shorter grass, each layer's edge a little off its own way - like the tree shells)
		// (only on the ground: a shell triangle stood up steep - between a raised vertex and
		// a low one - isn't grass)
		vec3 fn = cross(dFdx(v_world), dFdy(v_world));
		if (abs(fn.y) < 0.6 * length(fn)) {
			discard;
		}
		// Bigger with distance, never melting into a colour: blades from 8 cm, tufts from
		// 0.9 m, patches from 4 m, drifts from 15 m, each at least a few pixels (blades
		// BLADE_PX; tn_band: ~4) - further off the same pattern at 2, 4, 8... x, two sizes
		// blended (nothing swims), so far grass is still blades and tufts, and nothing finer
		// than a pixel sparkles as the view moves.
		const float BLADE = 0.08;
		float fw = foot;
		float f_t = 1.0;
		float f_p = 1.0;
		float tuft = tn_band(v_world.xz, 0.9, fw, vec2(0.0), 113);
		float bo = max(0.0, log2(fw * BLADE_PX / BLADE));
		float bi = floor(bo);
		float bf = bo - bi;
		float bs = BLADE * exp2(bi);
		float blade = mix(tn(v_world.xz / bs, 114), tn(v_world.xz / (bs * 2.0), 114), bf);
		blade = (blade - 0.5) * (1.0 + 0.9 * sin(3.1416 * bf)) + 0.5;   // (the blend's contrast back)
		float f_b = 1.0;
		vec4 gk = grass_kind(v_world.xz);   // (its colour: as the clumps')
		float r_far = 0.2 + 0.6 * tn_band(v_world.xz, 15.0, fw, vec2(0.0), 119);
		float r_patch = r_far * (0.55 + 0.9 * tn_band(v_world.xz, 4.0, fw, vec2(0.0), 118));
		float r_tuft = r_patch * (0.45 + 1.1 * tuft);
		float r_blade = r_tuft * (0.5 + 1.0 * blade);
		float reach = mix(r_far, mix(r_patch, mix(r_tuft, r_blade, f_b), f_t), f_p);
		reach += (tn_band(v_world.xz, mix(6.0, 1.2, f_t), fw, vec2(v_shell * 23.7), 121) - 0.5) * 0.18;
		float gone = mix(tn_band(v_world.xz, 4.0, fw, vec2(0.0), 116), tn_band(v_world.xz, 0.6, fw, vec2(0.0), 117), f_t);
		if ((shell_test ? 0.5 : v_shell) > reach || gone > cover * 1.15) {
			discard;
		}
		float fine = f_t;
		// the ground's colour (its layers' average: their smallest mip) - as the clumps
		ivec3 gl3; vec3 gw3;
		strongest(v_pal0, v_pal1, v_w0, v_w1, gl3, gw3);
		ivec2 gl = gl3.xy;
		float gt = gw3.y / max(gw3.x + gw3.y, 0.0001);
		vec3 ga = albedo_of(textureLod(tex_a, vec3(0.5, 0.5, float(gl.x)), 14.0));
		vec3 gb = albedo_of(textureLod(tex_a, vec3(0.5, 0.5, float(gl.y)), 14.0));
		float n2 = tn(wp / 60.0, 92);
		vec3 c = mix(ga, gb, gt) * v_ground.rgb * (0.85 + 0.3 * (n2 * 0.4 + n3 * 0.6));
		float n4 = tn(wp / 1700.0, 94);
		c *= mix(vec3(1.0), mix(vec3(0.9, 1.0, 0.88), vec3(1.1, 0.97, 1.06), n4), far_detail);
		// (foot to tip by layer only where each layer is a few pixels thick: else stripes)
		float g_sh = mix(0.6, v_shell, smoothstep(1.5, 4.0, v_stack_px / shell_count));
		c *= grass_tone(gk) * mix(GRASS_FOOT, GRASS_TIP, g_sh) * mix(vec3(1.0), GRASS_TIP_TINT, g_sh)
				* mix(0.9 + 0.2 * tuft, 1.0, 1.0 - fine);
		if (lod_colors) {
			c = mix(c, vec3(0.6, 1.0, 0.2), 0.6);
		}
		ALBEDO = c * (1.0 - fog) * shade;
		ALBEDO = OUTPUT_IS_SRGB ? to_srgb(ALBEDO) : ALBEDO;
		ROUGHNESS = mix(textureLod(tex_b, vec3(0.5, 0.5, float(gl.x)), 14.0).r,
				textureLod(tex_b, vec3(0.5, 0.5, float(gl.y)), 14.0).r, gt);   // (the ground's sheen)
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	} else if (v_shell > 0.0) {
		// ---- a canopy shell: tree tops, each a cone around a random point in a crown_size
		// cell, of random height (present by the canopy's density); this layer shows where
		// a top reaches its height, each layer's edge a little off in its own way
		// Skimming across the ground (under ~3 degrees, where they'd show as slices) the
		// canopy thins out through its own pattern. No rule by the angle that cuts whole
		// layers: flat land seen from high up is at nearly one angle far and wide, and a cut
		// there (every other layer looking down, none skimming) flipped whole stretches with
		// a metre of movement.
		vec3 vds = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float ndv = dot(vds, nw);
		vec2 sh = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz - alapok_scatter_cam.xz;
		float sd = sqrt(dot(sh, sh) + alapok_scatter_cam_dy * alapok_scatter_cam_dy) * alapok_scatter_zoom;
		float dens = v_canopy * shell_amount(sd) * smoothstep(0.76, 0.87, nw.y)
				* (1.0 - smoothstep(shell_distance * 0.85, shell_distance, dist))
				* smoothstep(SHELL_SKIM * 0.5, SHELL_SKIM * 2.0, ndv);
		// (none where it doesn't stand in for trees: near, the trees are there themselves - the
		// edge jitter below alone kept the bottom layer as a sheet floating by them, once near
		// chunks got shells for their grass)
		if (dens < 0.005) {
			discard;
		}
		float layer_n = v_shell * shell_count;
		// Tree tops never under CROWN_PX pixels wide: further off the cells are 2, 4, 8... x the
		// crown, two sizes blended as the distance changes (the same trees at a size, nothing
		// sparkles). With the layers standing a few pixels tall (vertex), a far forest is still
		// a canopy of tops, not a colour.
		float co = max(0.0, log2(CROWN_PX * foot / crown_size));
		float ci = floor(co);
		float cf = co - ci;
		float cs = crown_size * exp2(ci);
		vec2 dv0; vec2 dv1; float tint0; float tint1;
		float top0 = crown_top(v_world.xz, cs, int(ci), dens, dv0, tint0);
		float top1 = crown_top(v_world.xz, cs * 2.0, int(ci) + 1, dens, dv1, tint1);
		float top = mix(top0, top1, cf);
		vec2 dv = mix(dv0, dv1, cf);
		float tint = mix(tint0, tint1, cf);
		// each layer's edge a little off in its own way (never finer than a few pixels: tn_band)
		float jit = tn_band(v_world.xz, cs * 0.6, foot, vec2(layer_n * 17.3), 97);
		float reach = top + (jit - 0.5) * 0.3;
		if ((shell_test ? 0.5 : v_shell) > reach || canopy_height <= 0.0) {
			discard;
		}
		// darker low down (less light gets in), each tree its own shade
		// (as bright as the trees at the top - their colour is the trees' own, from their
		// card; a little darker down in the canopy)
		// (a shade per layer only where each layer is a few pixels thick: thinner, each crown
		// was a stack of 1-pixel stripes, light and dark, crawling as the view moved)
		float n_vis = shell_count * (dist > SHELL_HALF ? 0.5 : 1.0) * (dist > SHELL_QUARTER ? 0.5 : 1.0);
		float own = smoothstep(1.5, 4.0, v_stack_px / n_vis);
		float shade = mix(0.95, 0.7 + 0.45 * v_shell, own) * tint;
		vec3 c = canopy_color * shade * (0.9 + 0.2 * n3);
		if (lod_colors) {
			c = mix(c, vec3(1.0, 0.85, 0.1), 0.6);
		}
		// (the cone's slope: leaning out from the tree's middle)
		vec3 nc = normalize(nw + vec3(dv.x, 0.0, dv.y) * 1.2);
		ALBEDO = c * (1.0 - fog) * shade;
		BACKLIGHT = ALBEDO * 0.35;   // (light through the leaves: scatter_common's FOLIAGE_BACKLIGHT; linear on every renderer)
		ALBEDO = OUTPUT_IS_SRGB ? to_srgb(ALBEDO) : ALBEDO;
		ROUGHNESS = 0.95;
		NORMAL = normalize((VIEW_MATRIX * vec4(nc, 0.0)).xyz);
	} else {
		vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);   // world, towards the eye
		vec2 gdx = dFdx(wd);   // (the mip level for every layer read: textureGrad)
		vec2 gdy = dFdy(wd);
		bool detailed = dist < NORMAL_END && detail_strength > 0.0;
		float near = (1.0 - smoothstep(PARALLAX_END * 0.6, PARALLAX_END, dist)) * detail_strength;
		float n2 = tn(wp / 60.0, 92);

		// ---- the three strongest layers here - ground, rock or snow alike
		ivec3 li; vec3 lw;
		strongest(v_pal0, v_pal1, v_w0, v_w1, li, lw);
		// Each sampled at two sizes, by distance: near 1x and 8x, further 8x and 64x, far
		// 64x and 512x (FAR_STEP), the larger fading in as the smaller gets too fine to see;
		// their normal maps too.
		float lv = far_detail > 0.0 ? clamp(log2(max(dist, 1.0) / FAR_FROM) / log2(FAR_STEP), 0.0, 2.999) : 0.0;
		float band = floor(lv);
		float sa = pow(FAR_STEP, band);
		float sb = sa * FAR_STEP;
		float wb = lv - band;
		bool far_n = dist < FAR_NORMAL_END;
		float far_ns = (1.0 - smoothstep(FAR_NORMAL_END * 0.6, FAR_NORMAL_END, dist)) * (band > 0.0 ? 1.5 : 1.0);
		// from above, and on steep ground from the sides too (the same for every layer; the
		// sides only from where the ground gets steep: on gentle slopes they'd cost reads and
		// show nothing)
		vec3 bw = pow(abs(nw), vec3(4.0));
		bw.xz *= smoothstep(0.25, 0.4, slope);
		bw /= bw.x + bw.y + bw.z;
		vec2 suv_all = bw.x > bw.z ? vec2(wd.y, v_world.y) : vec2(wd.x, v_world.y);
		vec2 sgx = dFdx(suv_all);
		vec2 sgy = dFdy(suv_all);
		// parallax from the strongest layer's height (near only)
		vec2 off = vec2(0.0);
		if (near > 0.0 && bw.y > 0.02) {
			// (iterative: each step reads the height where the last one landed, so deep
			// relief - sand ripples - holds its shape instead of swimming)
			vec2 pdir = vdir.xz / max(vdir.y, 0.3) * layer_info[li.x].z * near;
			for (int pi = 0; pi < 6; pi++) {   // (6: the deeper sand holds still)
				float h0 = texture(tex_a, vec3((wd + off) / layer_info[li.x].x, float(li.x))).a;
				off = mix(off, pdir * (h0 - 0.5), 0.6);
			}
		}
		bool want_n = detailed || (far_n && band > 0.0);
		float ns_a = band > 0.0 ? far_ns : 1.0;
		float ns_b = far_ns * 1.5;
		// (a third only where it counts: biome borders, snow on rock)
		lw.z = lw.z > 0.05 ? lw.z : 0.0;
		lw /= lw.x + lw.y + lw.z;
		// (in a loop, not three calls: one copy of the reader in the compiled shader)
		vec3 albs[3];
		vec3 nrms[3];
		vec3 rs = vec3(0.0);
		vec3 hs = vec3(0.5);
		for (int k = 0; k < 3; k++) {
			albs[k] = vec3(0.0);
			nrms[k] = nw;
			if (k > 0 && lw[k] <= 0.01) {
				continue;
			}
			vec3 a; float r; vec3 nn; float hh;
			layer_read(li[k], nw, bw, wd, v_world.y, off, want_n, far_n, sa, sb, wb, ns_a, ns_b, gdx, gdy, sgx, sgy, a, r, nn, hh);
			if (layer_info[li[k]].w > 0.0) {
				a *= desert_shades(wp, layer_info[li[k]].w);
			}
			albs[k] = a;
			nrms[k] = nn;
			rs[k] = r;
			hs[k] = hh;
		}
		vec3 bl = lw;
		if (detailed) {
			// height blend: the higher surface shows through where they meet
			vec3 on = step(vec3(0.01), lw);
			vec3 mh = lw + hs * 0.6 * on;
			float top = max(mh.x, max(mh.y, mh.z)) - 0.2;
			bl = max(mh - top, vec3(0.0)) * on;
			bl /= max(bl.x + bl.y + bl.z, 0.0001);
		}
		vec3 alb = albs[0] * bl.x + albs[1] * bl.y + albs[2] * bl.z;
		float rough = dot(rs, bl);
		vec3 n_final = normalize(nrms[0] * bl.x + nrms[1] * bl.y + nrms[2] * bl.z);
		alb *= v_ground.rgb;
		// break up the tiling far away: large, soft brightness changes, and over kilometres
		// a little hue too (drier, greener, darker stretches)
		alb *= 0.85 + 0.3 * (n2 * 0.4 + n3 * 0.6);
		float n4 = tn(wp / 1700.0, 94);
		alb *= mix(vec3(1.0), mix(vec3(0.9, 1.0, 0.88), vec3(1.1, 0.97, 1.06), n4), far_detail);
		vec3 col = alb;

		// grain up close: single grains and small clumps of the sand (the user: "more grains to
		// see"), each scale fading out before it's smaller than a pixel (else it'd sparkle)
		float fp = length(gdx) + length(gdy);   // (m of ground per pixel, roughly)
		float g_fine = (1.0 - smoothstep(0.003, 0.012, fp)) * detail_strength;
		float g_mid = (1.0 - smoothstep(0.015, 0.07, fp)) * detail_strength;
		if (g_mid > 0.0) {
			float h1 = float(hash_u(ivec2(floor(wd * 240.0))) & 1023u) / 1023.0;   // (~4 mm grains)
			float m1 = tn(wd * 45.0, 97);    // (2 cm)
			float m2 = tn(wd * 11.0, 98);    // (9 cm clumps)
			float gr = (h1 - 0.5) * 0.12 * g_fine + ((m1 - 0.5) * 0.07 + (m2 - 0.5) * 0.06) * g_mid;
			gr += (step(0.98, h1) * 0.3 - step(h1, 0.015) * 0.15) * g_fine;   // (a few lighter and darker grains)
			col *= 1.0 + gr;
			// the light on them: a fine bumpiness
			vec2 bump = vec2(tn(wd * 45.0 + 3.7, 99) - 0.5, tn(wd * 45.0 - 5.1, 100) - 0.5) * 0.14 * g_mid
					+ vec2(h1 - 0.5, fract(h1 * 7.31) - 0.5) * 0.12 * g_fine;
			n_final = normalize(n_final + vec3(bump.x, 0.0, bump.y));
			
		}

		if (canopy_on && v_canopy > 0.001) {
			vec2 sh = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz - alapok_scatter_cam.xz;
			float sd = sqrt(dot(sh, sh) + alapok_scatter_cam_dy * alapok_scatter_cam_dy) * alapok_scatter_zoom;
			float keep = min(1.0, (canopy_from * canopy_from) / max(sd * sd, 1.0));
			float f = v_canopy * (1.0 - keep) * smoothstep(0.76, 0.87, nw.y);   // (not on cliffs; none above the snow line: Terrain)
			// crowns: lumps of light and shade a few metres wide (fading out where they'd shimmer)
			float crown = tn(wp / 7.0, 95) * 0.6 + tn(wp / 19.0, 96) * 0.4;
			float lumps = mix(crown, 0.5, smoothstep(1500.0, 5000.0, dist));
			col = mix(col, canopy_color * (0.55 + 0.9 * lumps) * (0.9 + 0.2 * n3), f);
			rough = mix(rough, 0.95, f);
			n_final = normalize(mix(n_final, nw, f));
		}

		float spec = ground_specular;
		rain_soak(wp, nw.y, col, rough, spec);
		if (lake_count > 0 && dist < 600.0) {
			lake_ground(v_world, dist, col, rough, spec, n_final);
		}

		if (lod_colors) {
			float lv = log2(max(v_cell, 2.5) / 2.5);
			vec3 hue = 0.5 + 0.5 * cos(6.2832 * (lv / 7.0 + vec3(0.0, 0.33, 0.67)));
			col = mix(col, hue, 0.55);
		}
		if (chunk_colors) {
			uint hc = hash_u(ivec2(round(v_chunk / max(v_cell, 1.0))));
			vec3 rc = vec3(float(hc & 255u), float((hc >> 8u) & 255u), float((hc >> 16u) & 255u)) / 255.0;
			col = mix(col, rc, 0.6);
		}
		ALBEDO = col * (1.0 - fog) * shade;
		ALBEDO = OUTPUT_IS_SRGB ? to_srgb(ALBEDO) : ALBEDO;
		ROUGHNESS = rough;
		SPECULAR = spec;
		NORMAL = normalize((VIEW_MATRIX * vec4(n_final, 0.0)).xyz);
	}
}
