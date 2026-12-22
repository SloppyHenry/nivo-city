shader_type spatial;
render_mode unshaded, cull_disabled;
// Terrain (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"

void fragment() {
	if (in_portal(wpos)) {
		discard;
	}
	ALBEDO = terrain_albedo(COLOR, CAMERA_VISIBLE_LAYERS);
}
