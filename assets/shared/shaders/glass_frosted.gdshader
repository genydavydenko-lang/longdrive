shader_type spatial;
// Frosted / patterned door glass (TLD's NewGlass_Door, Unity's GlassStainedBumpDistort): what's
// behind it seen through the glass, bent by the glass's relief (its normal map) and softened
// as frosted glass scatters it, a faint milky cast, and the light, the sky and the room's
// lamps glancing off its smooth face - more of them at a slant (Fresnel).
// Forward+: the blur from the screen's mipmaps; Compatibility: sharp, only bent.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 main_uv_scale = vec2(1.0, 1.0);
uniform vec2 main_uv_offset = vec2(0.0, 0.0);
uniform vec4 tint : source_color = vec4(0.93, 0.95, 0.96, 1.0);
uniform float distortion = 0.04;      // how far the relief bends the view (screen fraction)
uniform float frost = 3.0;            // blur (screen mip level): 0 clear .. 5 milky
uniform float milk = 0.07;            // a little scattered light added (frosted glass glows)
uniform float relief = 0.35;          // the relief's strength in the light
uniform float roughness = 0.22;
uniform vec2 normal_bias = vec2(0.16, 0.16);   // (the picture isn't centred on flat)

void fragment() {
	vec2 uv = UV * main_uv_scale + main_uv_offset;
	vec3 n = texture(normal_map, uv).rgb * 2.0 - 1.0;
	n.xy -= normal_bias;
	// the view through it, bent and frosted (two taps across the relief: a softer, glassy smear)
	float dist_k = clamp(1.0 / max(-VERTEX.z, 0.3), 0.3, 2.0);   // (nearer: the same relief bends more)
	vec2 off = n.xy * distortion * dist_k;
	vec3 behind = textureLod(screen_tex, SCREEN_UV + off, frost).rgb * 0.6
			+ textureLod(screen_tex, SCREEN_UV + off * 1.8, frost + 0.6).rgb * 0.4;
	float lum = dot(behind, vec3(0.299, 0.587, 0.114));
	behind = mix(behind, vec3(lum), 0.2);   // (frost greys colours a little)
	vec3 through = behind * tint.rgb + vec3(milk) * (0.35 + lum);
	// (the glass itself: dark and smooth - all it shows is what passes through and what glints)
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.0);
	EMISSION = through * (1.0 - fres * 0.6);
	METALLIC = 0.0;
	SPECULAR = 0.5 + fres * 0.5;
	ROUGHNESS = roughness;
	NORMAL_MAP = normalize(vec3(n.xy * relief, 1.0)) * 0.5 + 0.5;
	ALPHA = 1.0;
}
