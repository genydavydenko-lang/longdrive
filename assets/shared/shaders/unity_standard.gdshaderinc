// Recreation of Unity's built-in Standard (metallic) shader, so converted
// materials keep their look: colors, detail maps (x2 multiply, alpha mask,
// own tiling/UV set), smoothness sources, occlusion, emission, parallax.
// Materials are ShaderMaterials that only set these parameters.

group_uniforms main;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 main_uv_scale = vec2(1.0);
uniform vec2 main_uv_offset = vec2(0.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.5;

group_uniforms surface;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float smoothness : hint_range(0.0, 1.0) = 0.5;
uniform bool use_metallic_gloss_map = false;
uniform sampler2D metallic_gloss_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gloss_map_scale : hint_range(0.0, 1.0) = 1.0;
uniform bool smoothness_from_albedo_alpha = false;

group_uniforms normal;
uniform bool use_normal_map = false;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 1.0;

group_uniforms occlusion;
uniform sampler2D occlusion_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float occlusion_strength : hint_range(0.0, 1.0) = 0.0;

group_uniforms emission;
uniform bool use_emission = false;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 1.0;
uniform sampler2D emission_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms parallax;
uniform bool use_parallax = false;
uniform sampler2D parallax_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float parallax_height : hint_range(0.005, 0.08) = 0.02;

group_uniforms detail;
uniform bool use_detail = false;
uniform sampler2D detail_mask : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_detail_albedo = false;
uniform sampler2D detail_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_detail_normal = false;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_normal_scale = 1.0;
uniform vec2 detail_uv_scale = vec2(1.0);
uniform vec2 detail_uv_offset = vec2(0.0);
uniform bool detail_uses_uv2 = false;

vec3 unpack_n(vec4 t, float s) {
	vec2 xy = (t.xy * 2.0 - 1.0) * s;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

#if defined(MODE_FADEIN)
// (a better look fading in over the same mesh: grown a hair out along the normals, see-through by fade_in)
uniform float fade_in : hint_range(0.0, 1.0) = 1.0;
uniform float grow = 0.0015;
void vertex() {
	// (grow in metres: the mesh's own scale divided out - imported models are often scaled
	// 100x, and a hair in model space was a doubled door beside the real one)
	float s = max(length(MODEL_MATRIX[0].xyz), 1e-4);
	VERTEX += NORMAL * grow / s;
}
#endif

#if defined(MODE_PAINT)
// A car's paint (tld_paint.gd): the lacquer over it - a second, glossy layer that keeps its
// sharp reflections when the paint under it is dull
uniform float clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.06;
#endif
#if defined(MODE_ROAD)
// The road (tld_road.gd): its asphalt up close - the stones in it, worn smoother where the
// wheels run, a few lighter and darker chips (the user: "the asphalt more detailed, more grains")
varying vec3 road_w;
// (far off the road drawn a little higher, the further the more: the land's coarser far
// meshes stood through it in places - sand across the road, the user; near: as it is)
uniform float far_lift_from = 80.0;    // m from the camera where it starts
uniform float far_lift_rate = 0.003;   // m up per m further
uniform float far_lift_max = 1.5;
uniform float far_lift_more = 0.0015;  // m up per m further past where far_lift_max is reached (the far strip km out)
void vertex() {
	road_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(road_w - INV_VIEW_MATRIX[3].xyz);
	float full = far_lift_from + far_lift_max / far_lift_rate;
	float lift = clamp((d - far_lift_from) * far_lift_rate, 0.0, far_lift_max) + max(d - full, 0.0) * far_lift_more;
	if (lift > 0.0) {
		VERTEX = (inverse(MODEL_MATRIX) * vec4(road_w + vec3(0.0, lift, 0.0), 1.0)).xyz;
	}
}
float road_h(vec2 c) {
	uvec2 u = uvec2(ivec2(floor(c)));
	uint h = u.x * 0x8da6b343u ^ u.y * 0xd8163841u;
	h ^= h >> 13u; h *= 0x5bd1e995u; h ^= h >> 15u;
	return float(h & 1023u) / 1023.0;
}
float road_n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(road_h(i), road_h(i + vec2(1, 0)), f.x), mix(road_h(i + vec2(0, 1)), road_h(i + vec2(1, 1)), f.x), f.y);
}
#endif

void fragment() {
	vec2 uv = UV * main_uv_scale + main_uv_offset;
	vec2 duv = (detail_uses_uv2 ? UV2 : UV) * detail_uv_scale + detail_uv_offset;
	if (use_parallax) {
		vec3 v = normalize(normalize(-VERTEX) * mat3(TANGENT, -BINORMAL, NORMAL));
		float h = texture(parallax_map, uv).g * parallax_height - parallax_height * 0.5;
		vec2 off = h * (v.xy / (v.z + 0.42));
		off.y = -off.y;
		uv += off; duv += off;
	}
	vec4 alb = texture(albedo_texture, uv);
	vec3 col = alb.rgb * albedo_color.rgb;
	float a = alb.a * albedo_color.a;
	float mask = texture(detail_mask, uv).a;
	if (use_detail && use_detail_albedo) {
		// Unity _DETAIL_MULX2: x2 in gamma space, x4.59 in linear. The Compatibility renderer
		// samples the textures as they are (sRGB) and takes ALBEDO as sRGB (OUTPUT_IS_SRGB):
		// x2 there; x4.59 would light the detailed walls 2.3 times too bright.
		vec3 d = texture(detail_albedo, duv).rgb * (OUTPUT_IS_SRGB ? 2.0 : 4.59479380);
		col *= mix(vec3(1.0), d, mask);
	}
	vec2 mg;
	if (use_metallic_gloss_map) {
		vec4 m = texture(metallic_gloss_map, uv);
		mg = vec2(m.r, (smoothness_from_albedo_alpha ? alb.a : m.a) * gloss_map_scale);
	} else {
		mg = vec2(metallic, smoothness_from_albedo_alpha ? alb.a * gloss_map_scale : smoothness);
	}
	vec3 n = use_normal_map ? unpack_n(texture(normal_map, uv), normal_scale) : vec3(0.0, 0.0, 1.0);
	if (use_detail && use_detail_normal) {
		vec3 dn = unpack_n(texture(detail_normal, duv), detail_normal_scale);
		vec3 blended = normalize(vec3(n.xy + dn.xy, n.z * dn.z));
		n = normalize(mix(n, blended, mask));
	}
	float rough_out = 1.0 - mg.y;
#if defined(MODE_ROAD)
	{
		vec2 wp = road_w.xz;
		vec2 fdx = dFdx(wp);
		vec2 fdy = dFdy(wp);
		float fp = length(fdx) + length(fdy);
		float g_fine = 1.0 - smoothstep(0.003, 0.012, fp);
		float g_mid = 1.0 - smoothstep(0.012, 0.06, fp);
		if (g_mid > 0.0) {
			float s1 = road_h(wp * 160.0);              // (6 mm stones)
			float s2 = road_n(wp * 40.0);               // (2.5 cm)
			float s3 = road_n(wp * 7.0 + 31.0);         // (14 cm: worn and patchy)
			float gr = (s1 - 0.5) * 0.22 * g_fine + (s2 - 0.5) * 0.14 * g_mid + (s3 - 0.5) * 0.1 * g_mid;
			gr += (step(0.96, s1) * 0.6 - step(s1, 0.04) * 0.25) * g_fine;   // (pale chips, dark pits)
			col *= 1.0 + gr;
			vec2 bump = vec2(s2 - 0.5, road_n(wp * 40.0 + 17.0) - 0.5) * 0.3 * g_mid
					+ vec2(s1 - 0.5, fract(s1 * 5.17) - 0.5) * 0.5 * g_fine;
			n = normalize(n + vec3(bump, 0.0));
			// the stones' tops polished a bit (a soft sheen), the gaps dull
			rough_out = clamp(rough_out - (s1 - 0.4) * 0.25 * g_fine, 0.45, 1.0);
		}
	}
#endif
#if defined(MODE_PAINT)
	CLEARCOAT = clearcoat;
	CLEARCOAT_ROUGHNESS = clearcoat_roughness;
#endif
	ALBEDO = col;
	METALLIC = mg.x;
	ROUGHNESS = rough_out;
	NORMAL_MAP = n * 0.5 + 0.5;
	AO = mix(1.0, texture(occlusion_map, uv).g, occlusion_strength);
	AO_LIGHT_AFFECT = 0.0;
	if (use_emission) {
		EMISSION = emission_color.rgb * texture(emission_map, uv).rgb * emission_energy;
	}
#if defined(MODE_CUTOUT)
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
#elif defined(MODE_FADE)
	ALPHA = a;
#elif defined(MODE_FADEIN)
	ALPHA = fade_in;
#elif defined(MODE_TRANSPARENT)
	ALBEDO *= a; // Unity 'Transparent': diffuse premultiplied, highlights kept
	ALPHA = a;
#endif
}
