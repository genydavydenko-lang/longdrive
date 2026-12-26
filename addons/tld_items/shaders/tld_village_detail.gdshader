// The user's hand-coloured village materials (named by what they are: fal, fa, cserep...;
// tld_villages.gd): the user's colour, the pattern ours - a picture of that kind of surface
// (plaster, planks, tiles...) laid on from three sides in the world (no UVs needed), only its
// light and dark and its relief taken (the colour stays the user's), and over it: big soft
// patches lighter and darker, each building a shade its own, dirt splashed up the walls from
// the ground, darker streaks on the roofs.
shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = false;
uniform float tile_m = 2.5;          // m one copy of the picture covers
uniform float strength = 0.6;        // how much of its light and dark shows (0 none, 1 all)
uniform float relief = 0.8;          // how much of its normal map
uniform float variation = 0.12;      // the big patches (+-)
uniform float own_shade = 0.06;      // each building a little lighter / darker (+-)
uniform float ground_y = 0.0;        // world height of the village's ground
uniform float dirt_h = 0.9;          // m up the walls the dirt reaches
uniform vec4 dirt_col : source_color = vec4(0.55, 0.45, 0.33, 1.0);
uniform float dirt = 0.5;
uniform float streaks = 0.0;         // roofs: darker streaks and blotches
uniform float roughness = 0.9;
uniform float tri_sharp = 4.0;

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash1(vec3 p) {
	return fract(sin(dot(floor(p), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	vec3 N = normalize(w_nrm);
	N = FRONT_FACING ? N : -N;
	vec3 w = pow(abs(N), vec3(tri_sharp));
	w /= (w.x + w.y + w.z);
	vec3 s = sign(N);
	vec2 uvx = w_pos.zy / tile_m;
	vec2 uvy = w_pos.xz / tile_m;
	vec2 uvz = w_pos.xy / tile_m;
	uvx.x *= s.x;
	uvz.x *= -s.z;
	vec3 cx = texture(detail, uvx).rgb;
	vec3 cy = texture(detail, uvy).rgb;
	vec3 cz = texture(detail, uvz).rgb;
	float l = lum(cx) * w.x + lum(cy) * w.y + lum(cz) * w.z;
	float avg = max(lum(textureLod(detail, vec2(0.5), 11.0).rgb), 0.05);   // (the picture's mean)
	float k = mix(1.0, clamp(l / avg, 0.25, 1.8), strength);
	vec3 col = base_color.rgb * k;
	// big soft patches (the same picture, much larger)
	float big = lum(texture(detail, w_pos.xz / (tile_m * 17.0) + w_pos.y * 0.013).rgb) / avg;
	col *= 1.0 + (clamp(big, 0.4, 1.6) - 1.0) * variation * 2.0;
	// each building its own shade (by its position)
	float h = hash1(NODE_POSITION_WORLD * 0.37);
	col *= 1.0 + (h - 0.5) * 2.0 * own_shade;
	// dirt up the walls from the ground (upright faces), patchy
	float up = 1.0 - smoothstep(0.0, dirt_h * (0.6 + 0.8 * big * 0.5), w_pos.y - ground_y);
	float wall = 1.0 - abs(N.y);
	col = mix(col, col * dirt_col.rgb * 1.5, clamp(up * wall * dirt, 0.0, 1.0));
	// roofs: streaks down the slope and darker blotches
	if (streaks > 0.0) {
		float st = lum(texture(detail, vec2(w_pos.x * 0.9, w_pos.z * 0.9) / tile_m * 0.15).rgb) / avg;
		col *= 1.0 - streaks * smoothstep(0.9, 1.3, st) * 0.35;
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	if (has_normal) {
		vec3 nx = texture(detail_n, uvx).rgb * 2.0 - 1.0;
		vec3 ny = texture(detail_n, uvy).rgb * 2.0 - 1.0;
		vec3 nz = texture(detail_n, uvz).rgb * 2.0 - 1.0;
		nx.x *= s.x;
		nz.x *= -s.z;
		vec3 bx = vec3(nx.xy + N.zy, abs(nx.z) * N.x).zyx;
		vec3 by = vec3(ny.xy + N.xz, abs(ny.z) * N.y).xzy;
		vec3 bz = vec3(nz.xy + N.xy, abs(nz.z) * N.z);
		vec3 n_world = normalize(mix(N, normalize(bx * w.x + by * w.y + bz * w.z), relief));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(N, 0.0)).xyz);
	}
}
