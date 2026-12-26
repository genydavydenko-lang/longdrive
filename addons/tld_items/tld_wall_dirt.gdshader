// Dirt along the start house's walls (tld_house.gd): the terrain's dirt picture, patchy -
// thick by the wall, in uneven spots further out, gone by the strip's outer edge.
// UV.x: along the walls (m), UV.y: 0 at the wall .. 1 at the strip's edge.
shader_type spatial;
render_mode depth_draw_never, cull_disabled;

uniform sampler2D dirt : filter_linear_mipmap, repeat_enable;   // (read as stored: sRGB)
uniform sampler2D noise : filter_linear, repeat_enable;
uniform float tile = 1.2;    // m the dirt picture repeats over
uniform vec4 walls = vec4(-5.0, -5.0, 5.0, 5.0);   // the walls' rectangle (the house's x / z: min, max)
uniform float reach_max = 2.6;   // m: the farthest a patch reaches
// the back door's porch: the corner of the walls' rectangle the house leaves open (min x, min z) -
// its dirt from the walls round it as everywhere else, not the whole square (the owner's)
uniform vec4 porch = vec4(0.0);

varying vec3 wpos;
varying vec2 lpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lpos = VERTEX.xz;
}

void fragment() {
	vec2 w = wpos.xz / tile;
	// (much lighter than the dark earth picture - a dusty, sandy dirt, still darker than the sand)
	vec3 c = texture(dirt, w).rgb * vec3(1.62, 1.6, 1.5);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c, vec3(2.2));   // (Compatibility takes ALBEDO as sRGB)
	ROUGHNESS = 0.95;
	// how far out of the walls (round at the corners)
	vec2 q = max(max(walls.xy - lpos, lpos - walls.zw), vec2(0.0));
	float d = length(q);
	if (porch.z > porch.x) {
		// the walls are an L there: the rectangle beside the porch, and the one behind it
		vec2 q1 = max(max(vec2(porch.z, walls.y) - lpos, lpos - walls.zw), vec2(0.0));
		vec2 q2 = max(max(vec2(walls.x, porch.w) - lpos, lpos - vec2(porch.z, walls.w)), vec2(0.0));
		d = min(length(q1), length(q2));
	}
	// soft round patches: 2D noise on the ground (not along the wall - that drew spikes)
	// decides how far the dirt reaches here: broad swells and smaller lobes, all rounded
	float big = texture(noise, wpos.xz * 0.035).r;
	float mid = texture(noise, wpos.xz * 0.09 + vec2(0.31, 0.67)).r;
	float reach = reach_max * clamp(0.15 + 1.3 * (big - 0.35) + 0.55 * (mid - 0.5), 0.12, 1.0);
	float a = 1.0 - smoothstep(reach * 0.45, reach, d);
	// a little thinner towards its edge, unevenly (still soft)
	float fine = texture(noise, wpos.xz * 0.3).r;
	a *= mix(1.0, smoothstep(0.2, 0.6, fine), smoothstep(0.3, 1.0, d / max(reach, 0.01)));
	ALPHA = a * 0.92;
}
