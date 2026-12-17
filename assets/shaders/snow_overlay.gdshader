// Snow layer as next_pass on ground materials without own snow (terrain, curb,
// markings, median, paths): same drifts as weather_snow.gdshaderinc, drawn
// 1 cm above the surface and blended in, so the cover is closed on every
// ground and not only on the street and sidewalk shaders. Also draws the dark
// contact band next to each patch.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled;
#include "res://assets/shaders/weather_snow.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	VERTEX += NORMAL * 0.01;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Terrain meshes may be wound downward: snow always lies on the upper side.
	if (world_normal.y < 0.0) {
		world_normal = -world_normal;
	}
}

void fragment() {
	float snow = snow_amount(world_pos, world_normal);
	float contact = snow_contact(world_pos, world_normal) * 0.45;
	if (snow + contact <= 0.002) {
		discard;
	}
	ALBEDO = snow_color(world_pos) * snow;
	ALPHA = max(snow, contact);
	NORMAL = normalize((VIEW_MATRIX * vec4(snow_world_normal(world_pos, world_normal), 0.0)).xyz);
	ROUGHNESS = 0.85;
	SPECULAR = 0.35 * snow;
}
