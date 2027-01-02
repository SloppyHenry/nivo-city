shader_type spatial;
render_mode unshaded, cull_disabled;
// Terrain (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"
#include "res://assets/shaders/car_light.gdshaderinc"

void fragment() {
	if (in_portal(wpos)) {
		discard;
	}
	Ground g = terrain_ground(COLOR, length(VERTEX), CAMERA_VISIBLE_LAYERS);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - wpos);
	ALBEDO = terrain_night(g, eye);
	vec3 light = street_light(wpos, g.normal, eye, 1.0, 0.0).spread;
	light += car_light(wpos, g.normal, eye, 1.0, 0.0).spread;
	ALBEDO += g.albedo * light * SL_GROUND * 0.5;
}
