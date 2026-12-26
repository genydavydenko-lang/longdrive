shader_type spatial;
// A car's paint: TLD's material (Unity Standard, opaque) with a lacquer coat on it (tld_paint.gd).
render_mode blend_mix, depth_draw_opaque, cull_back;
#define MODE_PAINT
#include "res://assets/shared/shaders/unity_standard.gdshaderinc"
