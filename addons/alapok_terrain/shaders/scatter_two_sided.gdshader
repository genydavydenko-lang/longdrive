shader_type spatial;
render_mode cull_disabled;

// Scatter meshes, both sides drawn (leaf cards: a surface whose material had culling off).
// A leaf's back keeps the normal of its front (the engine turns it round): foliage is lit
// by where it faces in the crown, the same from either side.
#define SCATTER_KEEP_BACK_NORMAL

#include "res://addons/alapok_terrain/shaders/scatter_mesh.gdshaderinc"
