shader_type spatial;
// (car care: the next, better look of a piece fading in over it as it's rubbed - tld_cleaning.gd)
render_mode blend_mix, depth_draw_never, cull_back;
#define MODE_FADEIN
#include "res://assets/shared/shaders/unity_standard.gdshaderinc"
