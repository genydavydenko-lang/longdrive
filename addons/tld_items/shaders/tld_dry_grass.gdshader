shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords;
// The dead forest's dry grass (tld_dry_grass.gd): from the owner's Creature Forest
// (grass_blade.gdshader). Each blade a curved, tapering strip: it droops by its own weight,
// the wind bends it from its foot; the gusts come from a slowly moving noise, so waves run
// over the grass, the bending blades a little lighter. Far off the blades thin out, get
// shorter and take the ground's colour.
// INSTANCE_CUSTOM: how brown, a random number, how much it droops.

uniform float wind_strength = 0.5;
uniform vec2 wind_dir = vec2(1.0, 0.35);
uniform sampler2D gust_tex : filter_linear, repeat_enable;
uniform float gust_scale = 0.0222222;       // (1 / 45 m)
uniform vec2 origin_off = vec2(0.0);        // the floating origin (its remainder by 450 m)
uniform float fade_start = 13.0;
uniform float fade_end = 32.0;
uniform vec2 gust_off1 = vec2(0.0);         // (added up by tld_dry_grass.gd: no jumps as the wind changes)
uniform vec2 gust_off2 = vec2(0.0);
uniform vec3 straw_base : source_color = vec3(0.55, 0.45, 0.25);
uniform vec3 straw_tip : source_color = vec3(0.86, 0.76, 0.46);
uniform vec3 brown_base : source_color = vec3(0.42, 0.31, 0.2);
uniform vec3 brown_tip : source_color = vec3(0.68, 0.52, 0.33);

varying float v_far;
varying float v_t;
varying float v_brown;
varying float v_rnd;
varying float v_gust;

vec3 rot(vec3 v, vec3 a, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	return v * c + cross(a, v) * s + a * dot(a, v) * (1.0 - c);
}

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float t = UV.y;
	v_t = t;
	v_brown = INSTANCE_CUSTOM.x;
	v_rnd = INSTANCE_CUSTOM.y;
	float lean = INSTANCE_CUSTOM.z;
	vec3 o = VERTEX - base;
	vec3 n = NORMAL;
	float dist = length(base - CAMERA_POSITION_WORLD);
	float far_k = smoothstep(fade_start, fade_end, dist);
	o *= clamp(((1.0 - far_k) * 1.1 - v_rnd * 0.9) * 5.0, 0.0, 1.0);
	o *= 1.0 - 0.55 * far_k;
	v_far = far_k;
	vec3 side = normalize(MODEL_MATRIX[0].xyz);
	o = rot(o, side, lean * t);
	n = rot(n, side, lean * t);
	vec2 wd = normalize(wind_dir);
	vec2 gp = (base.xz + origin_off) * gust_scale;
	float g1 = textureLod(gust_tex, gp - gust_off1, 0.0).r;
	float g2 = textureLod(gust_tex, gp * 2.7 + vec2(0.37, 0.71) - gust_off2, 0.0).r;
	float gust = clamp((g1 - 0.32) * 1.9 + (g2 - 0.5) * 0.45, 0.0, 1.3);
	v_gust = gust;
	float ws = clamp(wind_strength, 0.0, 1.8);
	float flutter = sin(TIME * (2.3 + v_rnd * 1.9) + v_rnd * 31.0) * 0.07 + sin(TIME * (5.1 + v_rnd * 2.3) + v_rnd * 13.0) * 0.03;
	float bend = ws * (0.22 + 0.95 * gust) + flutter * (0.5 + ws);
	vec3 axis = normalize(vec3(wd.y, 0.0, -wd.x));   // (level, across the wind)
	o = rot(o, axis, bend * t);
	n = rot(n, axis, bend * t);
	VERTEX = base + o;
	NORMAL = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.45));
}

void fragment() {
	float t = v_t;
	vec3 straw = mix(straw_base, straw_tip, smoothstep(0.0, 0.85, t));
	vec3 brown = mix(brown_base, brown_tip, smoothstep(0.0, 0.85, t));
	vec3 col = mix(straw, brown, v_brown) * (0.82 + 0.36 * v_rnd);
	col *= 1.0 + v_gust * 0.22 * t;
	col = mix(col, mix(straw_base, brown_base, v_brown) * (1.1 + 0.3 * v_rnd), v_far * 0.6);
	ALBEDO = col;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.4;
	AO = mix(0.7, 1.0, smoothstep(0.0, 0.5, t));
	AO_LIGHT_AFFECT = 0.4;
}
