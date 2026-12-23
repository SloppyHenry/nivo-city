shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;
// Water of a basin under a roof: as pool_open.gdshader; WATER_ROOFED: no rings of rain.

#define WATER_ROOFED
#define WATER_CLEAR_M 5.0
#include "res://src/world/terrain/water/water_surface.gdshaderinc"
#include "res://src/world/terrain/water/water_fragment.gdshaderinc"
