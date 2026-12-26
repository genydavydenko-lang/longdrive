// TLD: creature-forest's fish (fish.gdshader), as it is.
shader_type spatial;
// Hal (models/fish1.glb, fish_school.gd): a farok úszás közben jobbra-balra csapkod (a test
// hátsó fele hullámzik), a szem pislog. A halak egy MultiMesh példányai; példányonként:
// INSTANCE_CUSTOM.x = a farokcsapás fázisa, .y = a szemhéj (1 nyitva, 0,1 csukva),
// .z = a csapás erőssége, .w = kanyarodás (a test ívben hajlik).
// A modell egységeiben: előre a -Z (a fej kb. z = -3), a farok vége z = +3,6; fent a +Y.
render_mode cull_disabled, specular_schlick_ggx;

uniform int part = 0;   // 0 test, 1 szemfehérje, 2 pupilla, 3 uszony
uniform sampler2D body_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec3 back_color : source_color = vec3(0.36, 0.43, 0.46);
uniform vec3 belly_color : source_color = vec3(0.86, 0.87, 0.82);
uniform vec3 fin_color : source_color = vec3(0.59, 0.66, 0.79);
uniform vec3 eye_center = vec3(0.07, 0.254, -1.707);

varying float v_y;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float z = VERTEX.z;
	// pislogás: a szem (és a pupilla) függőlegesen a közepe felé lapul
	if (part == 1 || part == 2) {
		VERTEX.y = eye_center.y + (VERTEX.y - eye_center.y) * c.y;
	}
	// farokcsapás: a hullám a fejtől a farok felé fut, hátul egyre nagyobb kitéréssel
	float w = smoothstep(-1.2, 3.6, z);
	w = w * w;
	float wave = sin(c.x - z * 0.9);
	float sway = wave * w * 0.85 * c.z;
	// a fej kicsit ellentétesen leng (így a hal "kígyózik", nem csak a farka mozog)
	sway -= sin(c.x) * (1.0 - smoothstep(-3.0, 0.0, z)) * 0.06 * c.z;
	// kanyarodás: ívben hajlik a test
	sway += c.w * z * z * 0.035;
	VERTEX.x += sway;
	// a normál a kitérés lejtésével fordul el (hogy a fény is hullámozzon)
	float dsd = cos(c.x - z * 0.9) * -0.9 * w * 0.85 * c.z;
	NORMAL = normalize(NORMAL + vec3(0.0, 0.0, -dsd) * abs(NORMAL.x));
	v_y = VERTEX.y;
}

void fragment() {
	vec3 col;
	float rough = 0.45;
	float spec = 0.5;
	if (part == 1) {
		col = vec3(0.93, 0.93, 0.9);
		rough = 0.2;
	} else if (part == 2) {
		col = vec3(0.02);
		rough = 0.15;
		spec = 0.8;
	} else if (part == 3) {
		col = fin_color;
		rough = 0.55;
	} else {
		if (has_tex) {
			col = texture(body_tex, UV).rgb;
		} else {
			// textúra nélkül: sötétebb hát, ezüstös has, halvány csíkokkal
			float t = smoothstep(-0.8, 0.9, v_y);
			col = mix(belly_color, back_color, t);
			col *= 0.92 + 0.08 * sin(UV.x * 60.0);
		}
		rough = 0.35;
		spec = 0.65;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
