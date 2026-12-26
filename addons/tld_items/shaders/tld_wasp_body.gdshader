shader_type spatial;
// Darázs kitinpáncél: a modell saját (objektum) koordinátáiból számolt rajzolat.
// part: 0 = potroh (sárga-fekete szelvények, középen fekete "nyilak", oldalt pöttyök),
//       1 = tor (fekete, sárga szegéllyel és foltokkal), 2 = fej (sárga arc, fekete fejtető),
//       3 = láb (felül fekete, lent sárgás), 4 = egyszínű (szem, csáp, rágó).
// Finom szőrzet-zaj, fényes kitin (clearcoat), peremfény a szőrös hatáshoz.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform int part = 0;
// ha a mesh kicsinyítve van "beégetve" (pl. kézben tartott tetem), ennyivel szorozzuk vissza
uniform float lp_scale = 1.0;
uniform vec3 yellow : source_color = vec3(0.96, 0.72, 0.06);
uniform vec3 black : source_color = vec3(0.035, 0.030, 0.024);
uniform vec3 plain_color : source_color = vec3(0.05, 0.04, 0.03);
uniform float abdomen_z0 = 0.61;
uniform float abdomen_z1 = 2.56;
uniform float roughness_base = 0.38;
uniform float clearcoat = 0.5;
// a csápok mozgatása (wasp.gd CURIOUS): csak a csáp anyagán
uniform bool is_antenna = false;
uniform float antenna_wiggle = 0.0;

varying vec3 lp;
varying vec3 ln;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				   mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			   mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				   mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	if (is_antenna && antenna_wiggle > 0.0) {
		// a csáp a feje tetejéről indul (kb. (0, 0.25, -1.1)): minél kijjebb, annál jobban leng
		vec2 d = VERTEX.xz - vec2(0.0, -1.1);
		float k = clamp(length(d) / 1.05, 0.0, 1.0);
		k *= k;
		float side = sign(VERTEX.x);
		float t = TIME;
		VERTEX.y += (sin(t * 21.0 + side * 1.7) * 0.6 + sin(t * 9.0 + side) * 0.4) * 0.22 * k * antenna_wiggle;
		VERTEX.z += cos(t * 16.0 + side * 2.3) * 0.16 * k * antenna_wiggle;
		VERTEX.x += sin(t * 13.0 + side) * 0.08 * k * antenna_wiggle * side;
	}
	lp = VERTEX * lp_scale;
	ln = NORMAL;
}

void fragment() {
	float n1 = vnoise(lp * 6.0);
	float n2 = vnoise(lp * 40.0);
	float hair = vnoise(lp * 150.0);
	vec3 col;
	if (part == 0) {
		float t = clamp((lp.z - abdomen_z0) / (abdomen_z1 - abdomen_z0), 0.0, 1.0);
		float seg = fract(t * 6.0 + 0.15);
		float dorsal = smoothstep(-0.1, 0.4, ln.y);
		float notch = exp(-pow(lp.x * 3.2, 2.0)) * 0.35 * dorsal;
		float band = 0.32 + notch + (n1 - 0.5) * 0.12;
		float is_black = 1.0 - smoothstep(band - 0.03, band + 0.03, seg);
		float spot = smoothstep(0.12, 0.05, length(vec2(abs(lp.x) - 0.35, (seg - 0.62) * 0.5))) * dorsal;
		is_black = max(is_black, spot);
		is_black = max(is_black, 1.0 - smoothstep(0.0, 0.06, t));
		// a fullánk felé sötétedik
		is_black = max(is_black, smoothstep(0.93, 1.0, t));
		col = mix(yellow, black, is_black);
	} else if (part == 1) {
		float edge = smoothstep(0.55, 0.62, abs(lp.x) + (n1 - 0.5) * 0.08) * step(lp.z, -0.05);
		float spots = smoothstep(0.1, 0.06, length(vec2(abs(lp.x) - 0.18, lp.z - 0.35))) * step(0.1, ln.y);
		col = mix(black, yellow, max(edge, spots));
	} else if (part == 2) {
		float top = smoothstep(0.05, 0.18, lp.y + (n1 - 0.5) * 0.1) * smoothstep(-0.95, -0.8, lp.z);
		col = mix(yellow, black, top);
	} else if (part == 3) {
		col = mix(yellow * vec3(1.0, 0.85, 0.6), black, smoothstep(-0.75, -0.55, lp.y));
	} else {
		col = plain_color;
	}
	col *= 0.85 + n2 * 0.25;
	col *= 0.9 + hair * 0.15;
	ALBEDO = col;
	// csillanás-szűrés: a kis, tükörsima felületeken (szem, páncél) a nap egy-egy pixelen
	// extrém fényesen csillanna meg, amit a ragyogás vibráló fénygömbbé fúj fel; ezért van
	// alsó határa az érdességnek, ami a távolsággal nő, és a lakkréteg is elhalványul
	float spec_far = smoothstep(4.0, 40.0, length(VERTEX));
	ROUGHNESS = max(clamp(roughness_base + (hair - 0.5) * 0.2, 0.04, 1.0), mix(0.28, 0.6, spec_far));
	SPECULAR = 0.55;
	CLEARCOAT = clearcoat * (1.0 - spec_far);
	CLEARCOAT_ROUGHNESS = 0.35;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
