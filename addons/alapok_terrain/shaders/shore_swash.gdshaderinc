// cf585: a partra kifutó, majd lassan visszahúzódó hullám (swash) és a nyoma.
// Közös óra a víz shaderének (a partra futó habvonalak) és a terep shaderének (a homokra kifutó
// vízhártya, a habos szegély, a nedves sötét sáv, ami lassan felszárad).
// pa: valódi (lebegő origó nélküli) vízszintes helyzet: wpos.xz + terrain_noise_off / 0.045.

const float SWASH_RATE = 0.2;      // hullám / s: 5 s-onként fut ki egy a partra
const float SWASH_RISE = 0.16;     // a ciklus ennyi része a kifutás (gyors, lassuló)
const float SWASH_END = 0.82;      // eddig húzódik vissza (lassan)
const float SWASH_DRY = 5.5;       // a nedves nyom felszáradásának ideje (s, exponenciális)

float swash_offset(vec2 pa) {
	// a part mentén nem egyszerre érkeznek a hullámok (a front végigsöpör a parton)
	return sin(pa.x * 0.07 + pa.y * 0.05) * 0.2 + sin(pa.x * 0.023 - pa.y * 0.031 + 1.3) * 0.25;
}

float sw_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sw_hash(i), sw_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(sw_hash(i + vec2(0.0, 1.0)), sw_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// a c-edik hullám kifutási magassága a vízszint fölött (m); a part mentén és hullámonként más
float swash_runup(float c, vec2 pa) {
	float r = sw_noise(pa * 0.05 + vec2(c * 7.31, c * 3.17));
	float big = step(0.8, sw_hash(vec2(c, 17.0)));   // néha egy nagyobb hullám feljebb fut
	return mix(0.035, 0.17, r * r) + big * 0.06;
}

// a vízhártya teteje a ciklus adott fázisában (a visszahúzódás végén kicsit a vízszint alá)
float swash_level(float ph, float R) {
	if (ph < SWASH_RISE) {
		return R * sin(ph / SWASH_RISE * 1.5707963);
	}
	return mix(R, -0.02, smoothstep(SWASH_RISE, SWASH_END, ph));
}

// y: a talaj magassága a vízszint fölött. Kimenet:
// film: most víz borítja (0..1), lip: a kifutó hullám habos szegélye, wet: a nedves nyom
// (1: friss, lassan 0-ra szárad), fresh: a frissen kiszabadult, még csillogó homok
void shore_swash(vec2 pa, float y, float t, out float film, out float lip, out float wet, out float fresh) {
	float T = t * SWASH_RATE + swash_offset(pa);
	float c = floor(T);
	float ph = T - c;
	film = 0.0;
	lip = 0.0;
	wet = 1.0 - smoothstep(-0.01, 0.05, y);   // a vízszint közvetlen közelében mindig nedves
	fresh = 0.0;
	for (int n = 0; n < 4; n++) {
		float cn = c - float(n);
		float R = swash_runup(cn, pa);
		// karéjos szegély: hullámonként máshol fut feljebb
		float ye = y + (sw_noise(pa * 0.55 + vec2(cn * 1.7, cn * 0.9)) - 0.5) * 0.03;
		if (ye >= R) {
			continue;
		}
		float phn = ph + float(n);
		if (n == 0) {
			float s = swash_level(ph, R);
			float d = s - ye;
			if (d > 0.0) {
				film = smoothstep(0.0, 0.006, d);
				lip = film * (1.0 - smoothstep(0.0, 0.03, d)) * (1.0 - 0.75 * smoothstep(SWASH_RISE, SWASH_END * 0.75, ph));
			}
			// még oda sem ért ebben a ciklusban
			float reach = asin(clamp(ye / R, -1.0, 1.0)) / 1.5707963 * SWASH_RISE;
			if (ye > 0.0 && ph < reach) {
				continue;
			}
		}
		// mikor húzódott le erről a magasságról a víz (a smoothstep megfordítva)
		float v = clamp((R - ye) / (R + 0.02), 0.0, 1.0);
		float x = 0.5 - sin(asin(1.0 - 2.0 * v) / 3.0);
		float ph_r = SWASH_RISE + (SWASH_END - SWASH_RISE) * x;
		float dt = (phn - ph_r) / SWASH_RATE;
		if (dt < 0.0) {
			wet = 1.0;
			continue;
		}
		wet = max(wet, exp(-dt / SWASH_DRY));
		fresh = max(fresh, exp(-dt / 0.9));
	}
}
