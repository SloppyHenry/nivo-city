shader_type spatial;
render_mode unshaded, cull_disabled;
// Terrain (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"

void fragment() {
	if (in_portal(wpos)) {
		discard;
	}
	Ground g = terrain_ground(COLOR, length(VERTEX), CAMERA_VISIBLE_LAYERS);
	ALBEDO = terrain_night(g, normalize(CAMERA_POSITION_WORLD - wpos));
}
