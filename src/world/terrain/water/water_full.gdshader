shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;
// Water, full level (`graphics.ssr` on): additionally reflections of what is on screen and a
// slightly refracted bed.

#define WATER_FULL
#include "res://src/world/terrain/water/water_surface.gdshaderinc"
#include "res://src/world/terrain/water/water_trace.gdshaderinc"
#include "res://src/world/terrain/water/water_fragment.gdshaderinc"
