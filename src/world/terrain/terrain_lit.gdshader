shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Terrain lit by the real lights (look: terrain_core.gdshaderinc).

#include "res://src/world/terrain/terrain_core.gdshaderinc"

uniform float lit = 0.62;

void fragment() {
	if (in_portal(wpos)) {
		discard;
	}
	Ground g = terrain_ground(COLOR, length(VERTEX), CAMERA_VISIBLE_LAYERS);
	float moon = max(dot(g.normal, moon_dir), 0.0) / moon_dir.y;
	float wet = smoothstep(0.55, 1.0, weather.x);
	float shade = (0.35 + 0.65 * min(moon, 2.2)) * mix(0.72, 1.2, g.height);
	ALBEDO = mix(g.albedo * lit * shade * mix(1.0, 0.6, wet), sea_color, g.sea);
	NORMAL = normalize((VIEW_MATRIX * vec4(g.normal, 0.0)).xyz);
	ROUGHNESS = mix(0.95, 0.4, wet);
	SPECULAR = mix(0.2, 0.5, wet);
}
