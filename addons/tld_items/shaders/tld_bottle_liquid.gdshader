// The liquid in a beer bottle (tld_bottle_liquid.gd), creature-forest's potion_liquid shader:
// the mesh is the bottle's whole inside, what's over the surface's plane cut away (the plane:
// its normal and height in the mesh's frame, set as the bottle moves). The inside (back) faces
// under the plane show as the surface: flat, lit with the plane's normal. A slow swirl and a few
// specks drift in it; see-through by its colour's alpha.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, diffuse_burley, specular_schlick_ggx;

uniform vec4 color : source_color = vec4(0.13, 0.40, 0.42, 0.62);
uniform vec4 plane = vec4(0.0, 1.0, 0.0, 0.05);
uniform float swirl = 0.18;
uniform float speck_amount = 0.04;

varying vec3 v_lp;

void vertex() {
	v_lp = VERTEX;
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	if (dot(v_lp, plane.xyz) > plane.w) {
		discard;
	}
	vec3 c = color.rgb;
	float t = TIME * 0.5;
	vec3 q = v_lp * 70.0;
	vec3 sw = vec3(q.x * cos(t) + q.z * sin(t), q.y + t * 1.3, -q.x * sin(t) + q.z * cos(t));
	float n = vnoise(sw) * 0.6 + vnoise(sw * 2.3 + vec3(7.1)) * 0.4;
	c *= mix(1.0 - swirl * 0.5, 1.0 + swirl * 0.4, smoothstep(0.35, 0.75, n));
	vec3 g = v_lp * 260.0 + vec3(sin(TIME * 0.7 + v_lp.y * 90.0) * 0.6, TIME * 1.5, cos(TIME * 0.5) * 0.4);
	vec3 cell = floor(g);
	float h = hash13(cell);
	float sp = 0.0;
	if (h < speck_amount) {
		vec3 o = vec3(hash13(cell + 3.1), hash13(cell + 7.7), hash13(cell + 1.3)) - 0.5;
		sp = 1.0 - smoothstep(0.08, 0.2, length(fract(g) - 0.5 - o * 0.5));
	}
	c = mix(c, min(c * 1.6 + 0.08, vec3(1.0)), sp * 0.6);
	float a = color.a;
	if (!FRONT_FACING) {
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(plane.xyz, 0.0)).xyz);
		c *= 1.12;
		a = min(a + 0.12, 1.0);
	}
	ALBEDO = c;
	ALPHA = a;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
