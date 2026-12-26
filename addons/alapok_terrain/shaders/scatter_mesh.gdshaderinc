// Scatter meshes (alapok_terrain/terrain_scatter.gd): one group of look-alike layers' things
// in one block, a MultiMesh of its near mesh or its stand-in. Per instance: its colour
// (brightness: multiplies COLOR) and INSTANCE_CUSTOM (scatter_common). COLOR.a: how much a
// vertex sways. A mesh with its own materials gets one of these per surface, with its
// picture (use_texture), tint and alpha cut.

#include "res://addons/alapok_terrain/shaders/scatter_common.gdshaderinc"

uniform bool use_texture = false;
// (as StandardMaterial3D samples it: the engine decodes the imported picture's sRGB)
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_tint = vec4(1.0);   // (sRGB, like StandardMaterial3D's albedo_color)
uniform float alpha_cut = 0.0;          // alpha scissor (0: none)
uniform float roughness = 0.9;

varying float v_fade;

void vertex() {
	float d;
	float keep;
	v_fade = 1.0;
	if (!scatter_visible(MODEL_MATRIX[3].xyz, INSTANCE_CUSTOM, d, keep)) {
		VERTEX = vec3(0.0);
	} else {
		v_fade = scatter_fade(d, keep, INSTANCE_CUSTOM);
		if (far) {
			VERTEX *= min(1.6, pow(max(keep, 0.0001), -0.12));   // (fewer, a little bigger)
		}
		float ph = INSTANCE_CUSTOM.g;
		// (the sway fades out with distance: far off a blade's swaying moved it across whole
		// pixels - flickering - while nobody can see it sway there)
		float near_sway = 1.0 - smoothstep(15.0, 45.0, d);
		VERTEX.xz += sway * near_sway * COLOR.a * vec2(sin(TIME * 1.3 + ph), cos(TIME * 1.1 + ph * 1.7)) * 0.6;
	}
}

void fragment() {
	if (scatter_dither_out(v_fade, FRAGCOORD.xy)) {
		discard;
	}
	// (COLOR: the vertex's times the instance's brightness)
	vec3 c = to_linear(COLOR.rgb);
	if (use_texture) {
		vec4 t = texture(albedo_texture, UV);
		// (cut leaves / blades keep their coverage in the smaller mips: far off, a few pixels
		// wide and swaying, they winked in and out - Golus' fix for alpha test)
		vec2 tdx = dFdx(UV * vec2(textureSize(albedo_texture, 0)));
		vec2 tdy = dFdy(UV * vec2(textureSize(albedo_texture, 0)));
		t.a *= 1.0 + max(0.0, 0.5 * log2(max(dot(tdx, tdx), dot(tdy, tdy)))) * 0.25;
		if (alpha_cut > 0.0 && t.a < alpha_cut) {
			discard;
		}
		// (Compatibility samples source_color textures as they are: sRGB)
		c *= (OUTPUT_IS_SRGB ? to_linear(t.rgb) : t.rgb) * to_linear(albedo_tint.rgb);
	}
	if (lod_colors) {
		c = mix(c, far ? vec3(0.1, 0.25, 1.0) : vec3(1.0, 0.25, 0.1), 0.6);
	}
	c *= 1.0 - scatter_fog(length(VERTEX));
	ALBEDO = OUTPUT_IS_SRGB ? to_srgb(c) : c;
	ROUGHNESS = roughness;
#ifdef SCATTER_KEEP_BACK_NORMAL
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	BACKLIGHT = c * FOLIAGE_BACKLIGHT;
	// (a back face keeps its front's normal: it faces away from the eye, and the highlight
	// worked out for that ran wild - single white sparks flickering on swaying grass blades.
	// Leaves and blades: a dull sheen, none on their backs.)
	SPECULAR = FRONT_FACING ? 0.15 : 0.0;
	ROUGHNESS = max(roughness, 0.85);
#endif
}
