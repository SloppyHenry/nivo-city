shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;
// Water of an open basin in a garden: the simple level, but one sees much deeper.

#define WATER_CLEAR_M 5.0
#include "res://src/world/terrain/water/water_surface.gdshaderinc"
#include "res://src/world/terrain/water/water_fragment.gdshaderinc"
