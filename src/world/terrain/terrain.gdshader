shader_type spatial;
render_mode unshaded, cull_disabled;
// Terrain (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"

void fragment() {
	ALBEDO = terrain_albedo();
}
