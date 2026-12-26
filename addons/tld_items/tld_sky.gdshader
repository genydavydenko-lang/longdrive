shader_type sky;
// TLD's sky: a cheap physical atmosphere. Sunlight crosses the air to every point of the sky,
// and the air scatters it toward you: Rayleigh scattering (blue more than red: a blue sky,
// paler toward the horizon where you look through more air) and Mie scattering off dust (a
// bright, whitish glow round the sun - a desert's air is dusty). The sunlight itself loses
// its blue on the long way through the air when the sun is low: a golden then orange-red
// sun, an orange glow along the horizon, the sky above it going from pale gold through pink
// to deep blue; with the sun just under the horizon the twilight - the glow lingering in the
// west, the pink belt over the dark blue earth's shadow in the east; then the night, deep
// blue with stars. The sun's disc limb-darkened, reddened like its light. The ground below
// the horizon a dim sand colour lit like the land. Set by tld_daynight.gd.

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);    // toward the sun (also under the horizon)
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float sun_power = 30.0;                 // the sun's light, before the air
uniform float turbidity = 1.1;                  // dust: 1 clean air .. 3 hazy
uniform float stars = 0.0;                      // 0 .. 1 at night
uniform float exposure = 1.0;
uniform vec3 ground_color : source_color = vec3(0.62, 0.48, 0.32);
uniform float overcast = 0.0;                   // rain clouds over all of it: 0 clear .. 1 dark grey
uniform float flash = 0.0;                      // a lightning's light in the clouds
uniform float sun_size = 0.0095;                // the disc's angular radius (rad): bigger than life, as in games

// optical depth of the air straight up, at red / green / blue
const vec3 TAU_R = vec3(0.058, 0.135, 0.33);   // (a little stronger than life: a deeper blue)
const float TAU_M_CLEAN = 0.06;
const float G = 0.82;   // Mie: how strongly forward (the twilight's glow)
const float G_WIDE = 0.62;      // the haze round the sun: wide, soft
const float HG_WIDE_W = 0.55;
const float G_TIGHT = 0.985;    // the corona hugging the disc
const float HG_TIGHT_W = 0.004;

// air mass along a ray this high (sin of its elevation): 1 straight up, ~38 at the horizon
float air_mass(float s) {
	float e = max(s, 0.0);
	float deg = asin(clamp(e, 0.0, 1.0)) * 57.2958;
	return 1.0 / (e + 0.50572 * pow(deg + 6.07995, -1.6364));
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sd = normalize(sun_dir);
	float h = dir.y;
	float e = sd.y;
	float mu = dot(dir, sd);
	vec3 tau_m = vec3(TAU_M_CLEAN * turbidity) * vec3(1.0, 0.95, 0.88);   // (dust: a touch warm)
	vec3 tau = TAU_R + tau_m;

	// the sunlight as it arrives (through the air at the sun's height; under the horizon it
	// goes on dimming, the twilight)
	float m_sun = air_mass(e);
	vec3 sun_t = exp(-tau * m_sun);
	float below = smoothstep(-0.16, 0.015, e);   // the earth's shadow taking over
	// (the air high up, where you look up, gets sunlight through less air than the ground:
	// the sky overhead stays blue at sunset while the horizon burns)
	float hv0 = max(h, 0.0);
	vec3 sun_t_high = exp(-tau * m_sun * mix(1.0, 0.3, sqrt(hv0)));
	vec3 sun_light = sun_t_high * sun_power * below;

	// scattering toward you along the view through the air
	float hv = max(h, 0.0);
	float m_view = air_mass(hv);
	float pr = 0.0596831 * (1.0 + mu * mu);
	// (two lobes: a soft wide haze and a tight bright corona - one strong forward lobe had
	// blown the sun up into a big white blot with no disc in it)
	float pm = 0.0795775 * (HG_WIDE_W * (1.0 - G_WIDE * G_WIDE) / pow(1.0 + G_WIDE * G_WIDE - 2.0 * G_WIDE * mu, 1.5)
			+ HG_TIGHT_W * (1.0 - G_TIGHT * G_TIGHT) / pow(1.0 + G_TIGHT * G_TIGHT - 2.0 * G_TIGHT * mu, 1.5));
	pm *= mix(0.45, 1.0, smoothstep(0.0, 0.3, e));   // (a low sun's glow: wide and coloured, not a white blaze)
	vec3 scat = (TAU_R * pr + tau_m * pm) / tau;
	vec3 inscatter = sun_light * scat * (1.0 - exp(-tau * m_view));
	// light scattered more than once: the sky never quite black by day, bluish
	float day_lit = smoothstep(-0.12, 0.25, e);
	inscatter += sun_power * vec3(0.004, 0.009, 0.022) * day_lit * (0.7 + 0.3 * (1.0 - hv));

	// twilight: the glow along the horizon toward the sun, and the pink belt (the Belt of
	// Venus) over the earth's shadow opposite it
	float tw = smoothstep(0.2, 0.0, abs(e - 0.01));
	float az_sun = max(dot(normalize(vec3(dir.x, 0.0, dir.z)), normalize(vec3(sd.x, 0.0, sd.z) + 1e-5)), 0.0);
	float near_h = exp(-hv * 9.0);
	inscatter += vec3(1.0, 0.34, 0.08) * (pow(az_sun, 2.5) * 1.6 + 0.25) * near_h * tw * smoothstep(-0.14, -0.01, e);
	float anti = max(-dot(normalize(vec3(dir.x, 0.0, dir.z)), normalize(vec3(sd.x, 0.0, sd.z) + 1e-5)), 0.0);
	float belt = smoothstep(0.02, 0.1, hv) * smoothstep(0.32, 0.12, hv);
	belt = smoothstep(0.015, 0.06, hv) * smoothstep(0.24, 0.08, hv);
	inscatter += vec3(0.42, 0.22, 0.28) * belt * anti * tw * 0.4 * smoothstep(-0.12, 0.0, e);
	inscatter += vec3(0.05, 0.07, 0.16) * smoothstep(0.12, 0.0, hv) * anti * tw * 0.4;

	// night: a deep blue, the stars
	vec3 night = vec3(0.0025, 0.004, 0.011) * (1.0 + 0.6 * (1.0 - hv));
	vec3 col = inscatter + night;
	if (stars > 0.001 && h > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 sp = dir * 240.0;
		vec3 cell = floor(sp);
		float r = hash13(cell);
		float d = length(fract(sp) - 0.5);
		float b = hash13(cell + 7.0);
		float twk = 1.0 + 0.35 * sin(TIME * (2.0 + b * 5.0) + r * 50.0);
		float star = step(0.9965, r) * smoothstep(0.42, 0.0, d) * (0.3 + 1.2 * b * b) * twk;
		vec3 scol = mix(vec3(0.8, 0.87, 1.0), vec3(1.0, 0.9, 0.78), step(0.7, hash13(cell + 3.0)));
		col += scol * star * stars * 1.6 * smoothstep(0.0, 0.15, h) * exp(-tau.b * m_view * 0.5);
	}

	// the sun's disc, limb-darkened, as reddened as its light
	if (!AT_CUBEMAP_PASS) {
		float ang = acos(clamp(mu, -1.0, 1.0));
		if (ang < sun_size * 1.3) {
			float r = ang / sun_size;
			float limb = 1.0 - 0.6 * (1.0 - sqrt(max(1.0 - min(r * r, 1.0), 0.0)));
			col += sun_t * below * 900.0 * limb * smoothstep(1.05, 0.97, r) * step(-0.01, h);
		}
	}

	// under the horizon: the land, dim, lit like it is
	if (h < 0.0) {
		float lit = max(e, 0.0) * 1.2 + 0.08;
		vec3 g = ground_color * sun_t * below * sun_power * 0.05 * lit + ground_color * night * 4.0;
		vec3 hz = inscatter + night;
		col = mix(hz, g, smoothstep(0.0, 0.08, -h));
	}
	// an overcast sky: one grey lid, lit by how much light gets through (brighter up high),
	// the sun's disc gone behind it
	if (overcast > 0.0) {
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		vec3 grey = vec3(0.55, 0.58, 0.62) * clamp(lum, 0.0, 6.0) * mix(0.75, 1.0, smoothstep(-0.05, 0.6, h));
		col = mix(col, grey * (1.0 - overcast * 0.55), overcast);
	}
	col += vec3(0.75, 0.8, 1.0) * flash * smoothstep(-0.1, 0.3, h);
	COLOR = col * exposure;
}
