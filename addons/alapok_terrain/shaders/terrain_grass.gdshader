shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque;

// Grass clumps near the camera (TerrainGrass): one MultiMesh on a grid that moves with the
// camera a cell at a time, so each clump stays put on the ground. Each instance only says
// which cell it is (INSTANCE_CUSTOM.rg: the cell's offset from cell_base); the shader picks
// the clump's place in its cell, turn and size from the cell's hash, and stands it on the
// ground from the grass map: heights (world, 2.5 m apart), rgba (the ground's tint, how much
// grass) and its two strongest ground layers (r, g; b: how far towards g) in 256 x 256
// textures that wrap around (map_off: the scene origin's texel). Its colour is worked out as
// the terrain's grass shells do (terrain.gdshaderinc): the layers' average colour (their
// smallest mip) x the tint x the ground's own light and hue changes - the same field.

uniform sampler2D height_map : filter_nearest, repeat_enable;
uniform sampler2D grass_map : filter_linear, repeat_enable;
uniform sampler2D layer_map : filter_nearest, repeat_enable;
uniform sampler2D blades : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_a : filter_linear_mipmap, repeat_enable;   // (the terrain's)
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tab : filter_linear, repeat_enable;           // (the terrain's)
uniform float far_detail = 1.0;
uniform vec2 map_off = vec2(0.0);
uniform float map_cell = 2.5;
uniform float map_size = 256.0;
uniform vec3 world_off = vec3(0.0); // world position of the scene's origin (floating origin)
uniform ivec2 cell_base = ivec2(0); // world cell of the grid's centre
uniform float spacing = 0.5;
uniform float reach = 40.0;         // clumps to here (thinning out over the last 40 %)
uniform float min_scale = 0.45;
uniform float max_scale = 0.65;
uniform float sway = 0.35;
uniform float alpha_cut = 0.5;
uniform bool use_blades = true;

const float GRASS_FOOT = 0.45;   // (terrain.gdshaderinc's grass shells the same)
const float GRASS_TIP = 1.35;
const vec3 GRASS_TIP_TINT = vec3(1.08, 1.06, 0.82);
varying vec3 v_col;
varying float v_rough;
varying float v_low;   // 0 at a blade's foot, 1 at its tip

uint hash_u(uvec2 v) {
	uint h = v.x * 1664525u + v.y * 22695477u + 374761393u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h = (h ^ (h >> 13u)) * 3266489917u;
	return h ^ (h >> 16u);
}

float tn(vec2 p, int k) {   // (as terrain.gdshaderinc's)
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(float((k * 37 + 11) & 255), float((k * 91 + 47) & 255));
	return textureLod(noise_tab, (mod(i + o, 256.0) + f + 0.5) / 256.0, 0.0).r;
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

// (as terrain.gdshaderinc's: the grass shells the same)
vec4 grass_kind(vec2 wp) {
	return vec4(0.0, smoothstep(0.55, 0.85, tn(wp / 23.0, 120)), tn(wp / 4.0, 118), tn(wp / 15.0, 119));
}

vec3 grass_tone(vec4 k) {
	return (0.75 + 0.5 * k.w) * (0.8 + 0.4 * k.z) * mix(vec3(1.0), vec3(1.15, 1.08, 0.7), k.y * 0.7);
}

// Alpha-cut blades thin out in the texture's smaller mips (their alpha averaged with the
// gaps) and, a few pixels wide far off, wink in and out as they sway: the cut alpha raised
// with the mip level keeps their coverage (Golus' "alpha to coverage" fix for alpha test).
float coverage_keep(vec2 uv, vec2 size) {
	vec2 dx = dFdx(uv * size);
	vec2 dy = dFdy(uv * size);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	return 1.0 + mip * 0.25;
}

float rnd(uint h, uint k) {
	return float((h >> k) & 1023u) / 1023.0;
}

// the map's texel coordinate for a scene position
vec2 map_tc(vec2 p) {
	return p / map_cell + map_off;
}

float height_at(vec2 p, out vec3 n) {
	vec2 tc = map_tc(p);
	vec2 f = fract(tc);
	ivec2 i = ivec2(floor(tc));
	int m = int(map_size);
	ivec2 a = ivec2((i.x % m + m) % m, (i.y % m + m) % m);
	ivec2 b = ivec2((a.x + 1) % m, (a.y + 1) % m);
	float h00 = texelFetch(height_map, ivec2(a.x, a.y), 0).r;
	float h10 = texelFetch(height_map, ivec2(b.x, a.y), 0).r;
	float h01 = texelFetch(height_map, ivec2(a.x, b.y), 0).r;
	float h11 = texelFetch(height_map, ivec2(b.x, b.y), 0).r;
	float dx = mix(h10 - h00, h11 - h01, f.y) / map_cell;
	float dz = mix(h01 - h00, h11 - h10, f.x) / map_cell;
	n = normalize(vec3(-dx, 1.0, -dz));
	return mix(mix(h00, h10, f.x), mix(h01, h11, f.x), f.y) - world_off.y;
}

void vertex() {
	v_rough = 0.9;
	v_col = vec3(0.0);
	vec3 origin = MODEL_MATRIX[3].xyz;
	ivec2 cell = cell_base + ivec2(INSTANCE_CUSTOM.rg);
	uint h = hash_u(uvec2(cell));
	// its place in the cell, turn and size
	vec2 at = origin.xz + (vec2(rnd(h, 0u), rnd(h, 10u)) - 0.5) * spacing;
	vec4 g = texture(grass_map, (map_tc(at) + 0.5) / map_size);
	// (every corner of its map cell must have grass: one next to a tile not in the map yet -
	// cleared, its heights old - stood on a wrong height, stretched into a floating sheet)
	vec2 tc0 = map_tc(at);
	ivec2 i0 = ivec2(floor(tc0));
	int mm = int(map_size);
	ivec2 a0 = ivec2((i0.x % mm + mm) % mm, (i0.y % mm + mm) % mm);
	ivec2 b0 = ivec2((a0.x + 1) % mm, (a0.y + 1) % mm);
	float corners = min(min(texelFetch(grass_map, a0, 0).a, texelFetch(grass_map, ivec2(b0.x, a0.y), 0).a),
			min(texelFetch(grass_map, ivec2(a0.x, b0.y), 0).a, texelFetch(grass_map, b0, 0).a));
	vec3 n0;
	float y0 = height_at(at, n0);
	float d = length(vec3(at.x, y0, at.y) - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(reach * 0.6, reach, d);
	vec2 wp0 = at + world_off.xz;
	vec4 gk0 = grass_kind(wp0);
	// (taller in the drifts and patches the shells have taller too)
	float sc = mix(min_scale, max_scale, rnd(h, 20u)) * (0.75 + 0.25 * g.a) * (0.7 + 0.35 * gk0.w + 0.25 * gk0.z);
	if (rnd(h, 5u) >= g.a * fade || g.a < 0.02 || corners <= 0.0) {
		VERTEX = origin + vec3(0.0, -1e5, 0.0);   // (not here: out of sight, no area)
	} else {
		float yaw = rnd(h, 15u) * 6.2832;
		vec3 local = VERTEX - origin;
		vec3 r = vec3(local.x * cos(yaw) - local.z * sin(yaw), local.y, local.x * sin(yaw) + local.z * cos(yaw)) * sc;
		r.xz *= 1.25;   // (a little wider than tall: tufts, not sprigs)
		vec2 p = at + r.xz;
		vec3 n;
		float y = height_at(p, n);
		y = clamp(y, y0 - 1.5, y0 + 1.5);   // (a blade's foot never far from the clump's)
		// the wind: gusts running across the field, the tips moving most
		float ph = dot(p, vec2(0.21, 0.17)) + rnd(h, 25u) * 1.5;
		vec2 w = vec2(sin(TIME * 1.6 + ph), cos(TIME * 1.3 + ph * 1.3)) * sway * 0.6 * sc * COLOR.a;
		VERTEX = vec3(p.x + w.x, y + r.y - 0.03, p.y + w.y);
		NORMAL = n;   // (lit as the ground: a field, not cards)
		// the ground's look here (as the grass shells')
		vec2 tc = map_tc(at);
		int m = int(map_size);
		ivec2 ti = ivec2(floor(tc + 0.5));
		vec4 ly = texelFetch(layer_map, ivec2((ti.x % m + m) % m, (ti.y % m + m) % m), 0);
		vec3 ga = albedo_of(textureLod(tex_a, vec3(0.5, 0.5, floor(ly.r * 255.0 + 0.5)), 14.0));
		vec3 gb = albedo_of(textureLod(tex_a, vec3(0.5, 0.5, floor(ly.g * 255.0 + 0.5)), 14.0));
		v_rough = mix(textureLod(tex_b, vec3(0.5, 0.5, floor(ly.r * 255.0 + 0.5)), 14.0).r,
				textureLod(tex_b, vec3(0.5, 0.5, floor(ly.g * 255.0 + 0.5)), 14.0).r, ly.b);   // (the ground's sheen too)
		vec2 wp = at + world_off.xz;
		vec3 c = mix(ga, gb, ly.b) * albedo_of(vec4(g.rgb, 1.0));
		c *= 0.85 + 0.3 * (tn(wp / 60.0, 92) * 0.4 + tn(wp / 400.0, 93) * 0.6);
		c *= mix(vec3(1.0), mix(vec3(0.9, 1.0, 0.88), vec3(1.1, 0.97, 1.06), tn(wp / 1700.0, 94)), far_detail);
		vec4 gk = grass_kind(wp);
		v_col = c * grass_tone(gk) * (0.88 + 0.24 * rnd(h, 3u));
	}
	v_low = COLOR.a;
}

void fragment() {
	float a = 1.0;
	float tone = 1.0;
	if (use_blades) {
		vec4 t = texture(blades, UV);
		a = t.a * coverage_keep(UV, vec2(textureSize(blades, 0)));
		tone = 0.85 + 0.15 * t.r;
	}
	if (a < alpha_cut) {
		discard;
	}
	// darker down among the blades, lighter at the tips (as the grass shells)
	ALBEDO = v_col * tone * mix(GRASS_FOOT, GRASS_TIP, v_low) * mix(vec3(1.0), GRASS_TIP_TINT, v_low);
	ALBEDO = OUTPUT_IS_SRGB ? to_srgb(ALBEDO) : ALBEDO;
	// (both sides lit as the ground: the engine turned the back's normal round, undone)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// (a blade's sheen dull whatever the ground's: a smooth ground's roughness on thin swaying
	// blades lit single pixels up and down - the grass flickered)
	ROUGHNESS = max(v_rough, 0.85);
	SPECULAR = FRONT_FACING ? 0.15 : 0.0;   // (the back faces away from the eye: no sparks)
}
