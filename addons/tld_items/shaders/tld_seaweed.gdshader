// TLD: creature-forest's seaweed; `air` for the reeds: shorter, quicker swaying.
shader_type spatial;
// Hínár a tavak fenekén (world.gd WATER_LIFE): keskeny, hullámos szalagok csomóban. A víz lassan
// ringatja őket (a tövük áll, a hegyük leng), a csomón belül is másképp. Áttetsző (a fény átsüt
// rajta), a csúcsszín (a hálóban) világos / sötét levelet jelöl, a példány színe az árnyalat.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float sway = 0.22;
uniform float pace = 1.0;

varying float v_t;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	v_t = UV.y;
	float ph = wp.x * 0.7 + wp.z * 0.5 + COLOR.a * 6.28;
	float k = h * h * sway;
	vec3 off = vec3(sin(TIME * pace * 0.8 + ph) * 0.8 + sin(TIME * pace * 1.9 + ph * 2.3) * 0.25,
			0.0, cos(TIME * pace * 0.65 + ph * 1.3) * 0.7);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off * k, 0.0)).xyz;
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 lin = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	ALBEDO = lin * (0.55 + 0.45 * v_t);
	ROUGHNESS = 0.45;
	SPECULAR = 0.4;
	BACKLIGHT = ALBEDO * 0.6;
}
