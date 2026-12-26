// The rock formations' look (tld_mountains.gd): one rock texture laid on from three sides in
// world space (triplanar: no stretching on the cliffs, whatever the model's UVs), or along the
// model's own UVs (a painted texture, bigrock9). PBR from that one picture: its brightness is
// the height - relief by parallax (stepped), normals from the height's slope (or the texture's
// own normal map), crevices darker (AO) and rougher, ledges a little smoother. A second, much
// larger copy of the same texture breaks up the tiling over hundreds of metres. The relief
// fades out with distance (it's only seen up close).
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_normal_tex = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool triplanar = true;
uniform float tile_m = 18.0;          // m one copy of the texture covers (triplanar)
uniform float macro_m = 140.0;        // the large copy, against tiling
uniform float macro_amount = 0.35;
uniform vec2 uv_scale = vec2(1.0);    // (along the UVs)
uniform float height_depth = 0.045;   // parallax depth (of a texture's width)
uniform float normal_strength = 3.0;
uniform float ao_amount = 0.55;
uniform float relief_far = 260.0;     // m: relief gone by here
uniform float tri_sharp = 4.0;

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float height_at(vec2 uv) {
	return lum(texture(albedo_tex, uv).rgb);
}

// Parallax along one projection: uv moved along the view (in that plane) by the height,
// a few steps (stepped occlusion, cheap).
vec2 parallax(vec2 uv, vec2 v_plane, float v_depth, float depth) {
	if (depth <= 0.0001) {
		return uv;
	}
	vec2 dir = v_plane / max(v_depth, 0.25) * depth;
	const int STEPS = 8;
	float layer = 1.0 / float(STEPS);
	float cur = 1.0;
	vec2 p = uv;
	float h = height_at(p);
	for (int i = 0; i < STEPS; i++) {
		if (h >= cur) {
			break;
		}
		cur -= layer;
		p -= dir * layer;
		h = height_at(p);
	}
	return p;
}

// The surface's slope in the texture (its normal there, z out of the surface).
vec3 tex_normal(vec2 uv, float px) {
	if (use_normal_tex) {
		vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
		n.xy *= normal_strength * 0.5;
		return normalize(n);
	}
	float h0 = height_at(uv);
	float hx = height_at(uv + vec2(px, 0.0));
	float hy = height_at(uv + vec2(0.0, px));
	return normalize(vec3((h0 - hx) * normal_strength, (h0 - hy) * normal_strength, 1.0));
}

void fragment() {
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = cam - w_pos;
	float dist = length(to_cam);
	vec3 V = to_cam / max(dist, 0.001);
	float relief = 1.0 - smoothstep(relief_far * 0.4, relief_far, dist);
	float depth = height_depth * relief;
	vec3 col;
	float h;
	vec3 n_world;
	if (triplanar) {
		vec3 N = normalize(w_nrm);
		N = FRONT_FACING ? N : -N;   // (drawn two-sided - a model's faces turned inside out: lit from the side you see)
		vec3 w = pow(abs(N), vec3(tri_sharp));
		w /= (w.x + w.y + w.z);
		vec3 s = sign(N);
		// (no parallax laid on from three sides: seen at a slant it slid the picture far
		// across the face - the "hologram" smear; the relief is in the normals and AO)
		vec2 uvx = w_pos.zy / tile_m;
		vec2 uvy = w_pos.xz / tile_m;
		vec2 uvz = w_pos.xy / tile_m;
		uvx.x *= s.x;   // (mirrored on the far sides: the picture reads the same way round)
		uvy.x *= s.y;
		uvz.x *= -s.z;
		vec3 cx = texture(albedo_tex, uvx).rgb;
		vec3 cy = texture(albedo_tex, uvy).rgb;
		vec3 cz = texture(albedo_tex, uvz).rgb;
		col = cx * w.x + cy * w.y + cz * w.z;
		h = lum(cx) * w.x + lum(cy) * w.y + lum(cz) * w.z;
		float px = 1.5 / 1024.0;
		vec3 nx = tex_normal(uvx, px);
		vec3 ny = tex_normal(uvy, px);
		vec3 nz = tex_normal(uvz, px);
		nx.x *= s.x;
		ny.x *= s.y;
		nz.x *= -s.z;
		// (whiteout blend, the usual way: each projection's normal onto its axis - the old
		// swizzle turned some faces' light inside out)
		vec3 bx = vec3(nx.xy + N.zy, abs(nx.z) * N.x).zyx;
		vec3 by = vec3(ny.xy + N.xz, abs(ny.z) * N.y).xzy;
		vec3 bz = vec3(nz.xy + N.xy, abs(nz.z) * N.z);
		n_world = normalize(mix(N, normalize(bx * w.x + by * w.y + bz * w.z), relief * 0.85 + 0.15));
		// the large copy: brightness drifting over the cliffs, not a repeating pattern
		vec3 m = texture(albedo_tex, w_pos.xz / macro_m).rgb * w.y
				+ texture(albedo_tex, w_pos.zy / macro_m).rgb * w.x
				+ texture(albedo_tex, w_pos.xy / macro_m).rgb * w.z;
		col *= mix(1.0, lum(m) * 2.0, macro_amount);
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	} else {
		vec2 uv = UV * uv_scale;
		// (the view in the surface's own frame)
		vec3 vt = vec3(dot(VIEW, TANGENT), dot(VIEW, -BINORMAL), dot(VIEW, NORMAL));
		uv = parallax(uv, vt.xy, max(abs(vt.z), 0.5), depth * 0.25);   // (gentle, and none of the slant's long slide)
		col = texture(albedo_tex, uv).rgb;
		h = lum(col);
		vec3 nt = tex_normal(uv, 1.0 / 1024.0);
		NORMAL_MAP = vec3(nt.xy * 0.5 * relief, nt.z) * 0.5 + 0.5;
	}
	float ao = mix(1.0 - ao_amount, 1.0, smoothstep(0.08, 0.55, h));
	ALBEDO = col * tint.rgb;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = mix(0.97, 0.78, smoothstep(0.2, 0.8, h));
	SPECULAR = 0.35;
	METALLIC = 0.0;
}
