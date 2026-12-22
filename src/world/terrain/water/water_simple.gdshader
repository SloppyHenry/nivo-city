shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;
// Water, simple level (`graphics.ssr` off): sky, direct lights and depth.

#include "res://src/world/terrain/water/water_surface.gdshaderinc"
#include "res://src/world/terrain/water/water_fragment.gdshaderinc"
