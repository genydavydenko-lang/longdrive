shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;

// Scatter impostor cards (alapok_terrain/terrain_scatter.gd): far things as a card facing
// the camera, showing a picture of the thing's own mesh (rendered at the start:
// TerrainImpostors), cut out by its alpha, lit by a picture of the mesh's normals (so the
// sun falls on it as on the mesh). It turns about the vertical, and leans back towards the
// camera a quarter of the angle you look down on it. Over a far forest's canopy shells
// (terrain.gdshader) the trees give way to them (one by one) as the shells come in.
// The quad's VERTEX.x / y are its width / height in the thing's own size.

#include "res://addons/alapok_terrain/shaders/scatter_common.gdshaderinc"

// (no source_color: converted here, the same on every renderer)
uniform sampler2D card : filter_linear_mipmap, repeat_disable;
uniform sampler2D card_normal : filter_linear_mipmap, repeat_disable;
uniform bool card_ready = false;
// darker than the picture: the mesh shades itself inside (its leaves shadow each other,
// and the light gets into the crown less); the picture is its colour as if lit all over
uniform float card_shade = 0.9;
uniform bool card_linear = false;   // (the picture holds linear colour: TerrainImpostors.stores_linear)

varying float v_bright;
varying float v_dfade;   // (dithered: crossing over with the mesh, thinning out)
varying vec3 v_right;   // view space: the card's right, up and towards the camera
varying vec3 v_up;
varying vec3 v_face;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float d;
	float keep;
	bool show = card_ready && scatter_visible(origin, INSTANCE_CUSTOM, d, keep);
	v_dfade = scatter_fade(d, keep, INSTANCE_CUSTOM);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	vec3 flat_dir = vec3(to_cam.x, 0.0, to_cam.z);
	flat_dir = length(flat_dir) > 0.001 ? normalize(flat_dir) : vec3(0.0, 0.0, 1.0);
	vec3 right = vec3(flat_dir.z, 0.0, -flat_dir.x);
	float steep = abs(to_cam.y) / max(length(to_cam), 0.001);   // sine of the angle down
	// leaning back: up turns towards the camera by a quarter of the angle you look down
	float lean = asin(clamp(steep, 0.0, 1.0)) * 0.25 * sign(to_cam.y);
	vec3 up = vec3(0.0, cos(lean), 0.0) - flat_dir * sin(lean);
	vec3 face = vec3(0.0, sin(lean), 0.0) + flat_dir * cos(lean);
	// giving way to the canopy shells (fade: how many stay)
	float v_fade = 1.0;
	if (shells_on && force_far == 0) {
		float can = scatter_canopy(INSTANCE_CUSTOM);
		// (only inside the forest: at its edges, where the canopy thins, the trees stay -
		// there a shell has nothing to stand against)
		v_fade = 1.0 - smoothstep(0.2, 0.6, shell_amount(d)) * smoothstep(0.55, 0.9, can);
	}
	v_bright = COLOR.r;
	float sc = length(MODEL_MATRIX[1].xyz) * min(1.6, pow(max(keep, 0.0001), -0.12));
	vec3 world = origin + right * VERTEX.x * sc + up * VERTEX.y * sc;
	// swaying as its mesh does (the top, the foot stays put)
	float ph = INSTANCE_CUSTOM.g;
	world.xz += sway * 0.6 * sc * (1.0 - UV.y) * vec2(sin(TIME * 1.3 + ph), cos(TIME * 1.1 + ph * 1.7));
	// (gone one by one, the same ones first: no screen-door dissolve)
	if (!show || fract(INSTANCE_CUSTOM.g * 13.7) >= v_fade) {
		world = origin;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	v_right = (VIEW_MATRIX * vec4(right, 0.0)).xyz;
	v_up = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	v_face = (VIEW_MATRIX * vec4(face, 0.0)).xyz;
	NORMAL = v_face;
}

void fragment() {
	vec4 c = texture(card, UV);
	if (c.a < 0.5 || scatter_dither_out(v_dfade, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = texture(card_normal, UV).rgb * 2.0 - 1.0;
	// (a little towards the viewer: leaves turned away from it would go black, where the
	// mesh would have others behind them lit)
	NORMAL = normalize(v_right * n.x + v_up * n.y + v_face * (max(n.z, 0.05) + 0.15));
	vec3 col = (card_linear ? c.rgb : to_linear(c.rgb)) * v_bright * card_shade;
	if (lod_colors) {
		col = mix(col, vec3(0.1, 0.25, 1.0), 0.6);
	}
	col *= 1.0 - scatter_fog(length(VERTEX));
	ALBEDO = OUTPUT_IS_SRGB ? to_srgb(col) : col;
	BACKLIGHT = col * FOLIAGE_BACKLIGHT;   // (light through the leaves, as the mesh's)
	ROUGHNESS = 0.9;
}
