// The start house's gravel road (tld_house_road.gd): brown gravel laid over the world (its
// texture by world x z), its edges ragged into the sand, two worn wheel ruts down it that fade
// where it fans out into the main road. UV.x: 0 .. 1 across, UV.y: m along; COLOR.r: how wide
// it is there (1: its own width, more: the fan).
shader_type spatial;
render_mode cull_disabled, depth_draw_always;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// (its height, from the picture's light and dark: the stones up, the mud between them down -
// tld_house_road.gd makes it) - parallax depth, the shade in the gaps, wetter mud between
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable;
uniform float depth = 0.035;      // m the stones stand over the mud between them
uniform vec3 tint = vec3(1.25, 0.98, 0.72);   // (the gravel texture is dark: a lighter, warmer brown)
uniform float tile = 3.0;
uniform float start_fade = 3.0;   // m it takes the sand to turn into gravel there
uniform float start_sand = 1.2;   // m along its line (it starts 0.8 m off the garage wall): 2 m of sand before the garage, the user's

varying vec3 wp;

// (p: whole numbers. In whole numbers all through: fract(sin(...) * 43758) came out different
// for the same corner asked from the two cells it's shared by, the card's rounding blown up -
// the noise broke along its cells: straight cuts and square steps in the edges, the owner's)
float h2(vec2 p) {
	uvec2 q = uvec2(ivec2(round(p))) * uvec2(1597334677u, 3812015801u);
	uint k = (q.x ^ q.y) * 1597334677u;
	k ^= k >> 15u;
	k *= 2246822519u;
	k ^= k >> 13u;
	return float(k >> 8u) / 16777215.0;
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// further off, drawn a little in front of where it is (along the view: on the screen it
	// stays where it is): the far ground, coarser, covered it - the road seemed to appear
	// only 15-20 m ahead, the user's
	vec3 vv = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float vd = length(vv);
	// (near by only a hair: the straight bites in its edge weren't the ground but the noise
	// (h2); 4 cm hid the tyre tracks lying on it when looked down on)
	float pull = max(0.01, 0.004 * vd * smoothstep(15.0, 60.0, vd));   // (more: a thing lying on it hid in it)
	POSITION = PROJECTION_MATRIX * vec4(vv * (1.0 - pull / max(vd, 0.1)), 1.0);
}

void fragment() {
	// parallax: the stones stand up, the gaps sink (looked for along the view, world x z -
	// the road is about flat)
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 uv = wp.xz / tile;
	float vy = max(v.y, 0.18);
	vec2 stepv = -v.xz / vy * depth / tile;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(12.0, 30.0, dist);   // (only near: far off it's not seen and costs)
	float hgt = texture(height_tex, uv).r;
	if (near > 0.0) {
		const int N = 12;
		float layer = 1.0 / float(N);
		float cur = 1.0;
		vec2 duv = stepv * layer * near;
		vec2 puv = uv;
		float ph = hgt;
		for (int i = 0; i < N; i++) {
			if (ph >= cur) break;
			cur -= layer;
			puv += duv;
			ph = texture(height_tex, puv).r;
		}
		// (between the last two steps)
		float after = ph - cur;
		float before = texture(height_tex, puv - duv).r - (cur + layer);
		float w = after / (after - before + 1e-5);
		uv = mix(puv, puv - duv, clamp(w, 0.0, 1.0));
		hgt = texture(height_tex, uv).r;
	}
	vec3 a = texture(albedo_tex, uv).rgb;
	// ragged edge: gone where the sand takes over
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;           // 0 at its edges, 1 in its middle
	float n = vn(wp.xz * 0.9) * 0.6 + vn(wp.xz * 5.0) * 0.4;
	// (and a slow wander, a metre in and out every few metres: the edge slopes down into the
	// sand, and where it goes under - a straight line on the levelled ground - the fine fringe
	// was hidden; the edge looked ruler-straight, the user's)
	float wander = vn(wp.xz * 0.22 + vec2(17.3, 5.1)) - 0.5;
	// (the stones reach further out, the sand fills the gaps between them first; and nothing
	// left at the strip's own edge: that's a straight line)
	float keep = edge * 3.0 + (n - 0.5) * 1.1 + wander * 1.6 + (hgt - 0.45) * 0.7 - 0.15;
	keep += smoothstep(0.2, 0.5, edge) * 1.2;   // (the sand no further in than the wheel ruts)
	keep = min(keep, 0.35 + edge * 9.0);
	// at the garage: 2 m of sand before it, then the sand turns slowly into gravel over 3 m
	// (faded in, not cut: the user's - a soft, slightly uneven blend)
	float start = clamp((UV.y - start_sand) / start_fade + (n - 0.5) * 0.25, 0.0, 1.0);
	float fade = smoothstep(0.0, 1.0, start);
	if (keep < 0.35 || fade <= 0.002) {
		discard;
	}
	// the ruts: two darker, smoother strips a car's track apart
	float across = abs(UV.x - 0.5) * 2.0 * COLOR.r;     // (in its own widths from the middle)
	float rut = smoothstep(0.16, 0.04, abs(across - 0.36)) * clamp(2.0 - COLOR.r, 0.0, 1.0);
	// big soft blotches: damper, darker patches; sand blown over it near the edges
	float blot = vn(wp.xz * 0.15);
	// (lighter, brownish, the user's: the texture's own shades - the stones, their edges - kept,
	// its grey-purple turned to a light brown)
	float l = dot(a, vec3(0.3, 0.55, 0.15));
	vec3 brown = vec3(0.7, 0.5, 0.31) * (0.6 + 1.0 * l);
	vec3 col = mix(a * tint, brown, 0.85) * (0.85 + 0.3 * blot) * (1.0 - 0.18 * rut);
	float gap = 1.0 - smoothstep(0.25, 0.6, hgt);   // (the mud between the stones)
	col *= 1.0 - 0.25 * gap;
	vec3 sand = vec3(0.78, 0.64, 0.45);
	col = mix(col, sand, smoothstep(0.9, 0.35, keep) * 0.6 * fade);
	ALBEDO = col;
	ALPHA = fade * smoothstep(0.35, 0.95, keep);   // (its last bit fades softly into the sand, not cut)
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.4, 0.5, rut);
	// stones a little worn and smooth on top, the damp mud between them less rough still
	ROUGHNESS = mix(mix(0.82, 0.62, gap), 0.75, rut * 0.5) + 0.1 * (blot - 0.5);
	SPECULAR = 0.4;
	AO = mix(1.0, 0.55, gap);
	AO_LIGHT_AFFECT = 0.25;
}
