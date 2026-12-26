shader_type spatial;
// One puff of exhaust smoke (tld_exhaust.gd): a billboard lit as a soft ball, its edge eaten by
// moving noise that thins it out as it ages, faded where it meets the ground or a wall.
// Per puff (the MultiMesh's custom data): x its turn, y its age 0..1, z its seed, w how hot it
// still is (it glows a little warmer against the sun when fresh).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft_distance = 0.6;
uniform vec2 near_fade = vec2(0.3, 1.2);   // m from the eye: nothing nearer than x, all of it from x + y on

varying float v_age;
varying float v_seed;
varying float v_size;

void vertex() {
	// (a billboard, turned by the puff's own turn)
	float a = INSTANCE_CUSTOM.x;
	mat4 mat_world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	mat_world = mat_world * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	v_size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat_world * mat4(vec4(v_size, 0.0, 0.0, 0.0), vec4(0.0, v_size, 0.0, 0.0),
			vec4(0.0, 0.0, v_size, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_seed = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	// billowing: two layers of noise drifting apart as it ages
	vec2 o = vec2(v_seed * 7.13, v_seed * 3.71);
	float n1 = texture(noise, UV * 0.45 + o + vec2(v_age * 0.12, -v_age * 0.09)).r;
	float n2 = texture(noise, UV * 1.1 - o * 1.7 + vec2(-v_age * 0.2, v_age * 0.15)).r;
	float n = n1 * 0.65 + n2 * 0.35;
	// round, soft at the rim; the older, the more the noise eats it (it tears into wisps)
	float ball = 1.0 - smoothstep(0.15, 1.0, r);
	float eat = mix(0.22, 0.7, v_age);
	float d = smoothstep(eat, eat + 0.28, (n * 1.25 + 0.1) * ball);
	float alpha = d * clamp(COLOR.a, 0.0, 1.0);
	// soft where it meets the ground, the car, a wall
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float scene_z = up.z / up.w;
	alpha *= clamp((VERTEX.z - scene_z) / max(soft_distance * v_size * 0.5, 0.05), 0.0, 1.0);
	// (close to the eye: thinner, no wall of grey in the face)
	alpha *= clamp((-VERTEX.z - near_fade.x) / near_fade.y, 0.0, 1.0);
	if (!(alpha > 0.004)) {
		discard;   // (a NaN too)
	}
	// lit as a ball: its normal bulges out of the quad, wobbled by the noise
	vec3 nrm = normalize(vec3(vec2(p.x, -p.y) * 0.8 + (vec2(n1, n2) - 0.5) * 0.6, sqrt(max(1.0 - r * r, 0.0)) + 0.35));
	NORMAL = nrm;   // (the billboard faces the eye: view space as it is)
	ALBEDO = clamp(COLOR.rgb, vec3(0.0), vec3(1.0)) * mix(0.82, 1.0, n);
	BACKLIGHT = ALBEDO * 0.55;   // (the sun through it)
	ROUGHNESS = 1.0;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
