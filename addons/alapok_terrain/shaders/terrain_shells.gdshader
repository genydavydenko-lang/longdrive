shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// The far forests' canopy shells (terrain.gdshaderinc), both sides drawn: from below,
// looking up at a wooded ridge, its canopy stands against the sky.
// No depth written: drawn after every chunk's ground (render_priority 1), tested against it
// and everything near, the layers painting over each other bottom to top. Written, the
// layers fought each other far away (metres apart where a depth step is hundreds of metres)
// and flickered as the rounding changed with every move.

#include "res://addons/alapok_terrain/shaders/terrain.gdshaderinc"
