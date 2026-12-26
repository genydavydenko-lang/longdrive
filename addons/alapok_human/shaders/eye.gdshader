// Eye of the human model (HumanModel): the texture is greyscale (white sclera, grey iris); the iris
// gets a colour, and so can the white and the pupil.
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 iris : source_color = vec4(0.42, 0.26, 0.12, 1.0);
uniform vec4 white : source_color = vec4(1.0);
uniform vec4 pupil : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// The two pupils' places in the texture.
const vec2 PUPIL_A = vec2(0.2915, 0.7095);
const vec2 PUPIL_B = vec2(0.7070, 0.2970);

void fragment() {
	// (right at the camera - my own head in first person - not drawn, like the rest of the body)
	if (length(VERTEX) < 0.2) {
		discard;
	}
	vec4 tx = texture(tex, UV);
	vec3 t = tx.rgb;
	// (the clear cornea in front of the iris is the see-through part of the texture)
	ALPHA = tx.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float l = dot(t, vec3(0.333));   // (linear: sclera ~0.9, iris ~0.1, pupil ~0)
	vec3 ir = iris.rgb * clamp(0.45 + l * 3.5, 0.0, 1.0) * smoothstep(0.015, 0.07, l);
	float d = min(distance(UV, PUPIL_A), distance(UV, PUPIL_B));
	ir += pupil.rgb * (1.0 - smoothstep(0.034, 0.039, d));
	ALBEDO = mix(ir, t * white.rgb, smoothstep(0.3, 0.6, l));
	ROUGHNESS = 0.15;
	SPECULAR = 0.6;
}
