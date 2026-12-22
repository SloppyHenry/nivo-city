shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Underground view: the terrain see-through, so tunnels and pipes below show
// (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"

uniform float opacity = 0.22;

void fragment() {
	if (in_portal(wpos)) {
		discard;
	}
	ALBEDO = terrain_albedo(COLOR, CAMERA_VISIBLE_LAYERS);
	ALPHA = opacity;
}
