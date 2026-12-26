shader_type spatial;
// Feathers for the crow (tld_crows.gd), from creature-forest's fur_shell.gdshader (the horses'
// coat): the body drawn again in shells, a little further out each, only the combed strands
// kept - long, flat, laid back along the body like feathers - the outer ones bent by the wind
// and the flight. No UV needed: cells from the model's own space.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.02, 0.02, 0.025, 1.0);
uniform float shell = 0.5;            // this shell's height (0: the root, 1: the tip)
uniform float fur_length = 0.02;      // feather length (m)
uniform float density = 70.0;         // strands per metre of the model
uniform float thickness = 0.8;
uniform vec3 wind = vec3(0.0);        // wind + the air of the flight (world)
uniform float sway = 1.2;
uniform float base_shade = 0.6;
uniform float flutter_strength = 0.5;
uniform float flutter = 0.5;
uniform float lean = 1.6;             // the strand's tip leans this many cells (laid back)
uniform float streak = 3.0;           // ...and is this much longer than wide (a feather)
uniform vec2 comb_dir = vec2(0.0, 1.0);
uniform float fade = 1.0;             // 1: all shells; less: the tips fade out (far off)

varying vec3 v_lp;
varying vec3 v_ln;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

void vertex() {
	v_lp = VERTEX;
	v_ln = NORMAL;
	vec3 wl = (inverse(MODEL_MATRIX) * vec4(wind, 0.0)).xyz;
	float t = TIME;
	float gust = sin(t * 2.3 + VERTEX.x * 30.0 + VERTEX.z * 20.0) * 0.5 + sin(t * 6.7 + VERTEX.y * 90.0 + VERTEX.x * 70.0) * 0.35;
	float bend = shell * shell;
	vec3 n = normalize(NORMAL);
	vec3 wt = wl - n * dot(wl, n) * 0.6;
	VERTEX += n * fur_length * shell + wt * bend * fur_length * sway * (1.0 + gust * 0.45);
	float f = sin(t * 9.0 + v_lp.x * 31.0 + v_lp.z * 23.0 + v_lp.y * 40.0) + 0.5 * sin(t * 15.0 + v_lp.x * 110.0 - v_lp.y * 70.0);
	vec3 fl = (inverse(MODEL_MATRIX) * vec4(vec3(1.0, 0.5, -0.7) * f, 0.0)).xyz;
	VERTEX += fl * flutter * flutter_strength * bend * fur_length;
}

void fragment() {
	if (shell > 0.35 + 0.65 * fade + 0.001) {
		discard;
	}
	vec3 an = abs(v_ln);
	vec2 uvp = an.x > an.y && an.x > an.z ? v_lp.yz : (an.y > an.z ? v_lp.xz : v_lp.xy);
	vec2 g = uvp * density;
	vec2 base_c = floor(g - 0.5);
	bool hit = false;
	float rnd = 0.0;
	for (int i = 0; i < 2; i++) {
		for (int j = 0; j < 2; j++) {
			vec2 cell = base_c + vec2(float(i), float(j));
			float cr = hash12(cell);
			float clen = 0.55 + 0.45 * cr;
			if (shell > clen) {
				continue;
			}
			vec2 fc = g - (cell + 0.5);
			vec2 jit = (hash22(cell) - 0.5) * 0.9;
			vec2 dir = normalize(comb_dir + (hash22(cell + 17.0) - 0.5) * 0.5);
			vec2 d = fc - (jit + dir * lean * (shell - 0.5));
			vec2 q = vec2(dot(d, dir) / streak, dot(d, vec2(-dir.y, dir.x)));
			float r = thickness * 0.5 * (1.0 - shell / clen * 0.85);
			if (length(q) <= r) {
				hit = true;
				rnd = cr;
			}
		}
	}
	if (!hit) {
		discard;
	}
	float shade = mix(base_shade, 1.06, shell) * (0.9 + 0.2 * rnd);
	ALBEDO = albedo_color.rgb * shade;
	ROUGHNESS = 0.55;      // (a crow's feathers have a dull sheen)
	SPECULAR = 0.35;
}
