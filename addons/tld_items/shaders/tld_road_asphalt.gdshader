shader_type spatial;
// The road's asphalt: TLD's road material (Unity Standard, opaque) with its grain up close.
render_mode blend_mix, depth_draw_opaque, cull_back;
#define MODE_ROAD
#include "res://assets/shared/shaders/unity_standard.gdshaderinc"
