// Merged plain surface of flattened GLB models (street furniture, street
// trees): vertex color as albedo, matte. With snow: faces pointing up get the
// flat snow (bench seats, bin lids); tree crowns (green dominant vertex
// colors) get no painted snow, their cushions come from SnowCaps.
shader_type spatial;
render_mode cull_disabled;
#include "res://assets/shaders/weather_snow.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = COLOR.rgb;
	float green = base.g - max(base.r, base.b);
	float foliage = clamp(green * 6.0, 0.0, 1.0);
	vec3 face = snow_face_normal(v_world);
	// Foliage gets its snow as cushions (SnowCaps), not painted on.
	float snow = snow_amount(v_world, face) * (1.0 - foliage);
	ALBEDO = mix(base, snow_color(v_world), snow);
	EMISSION = snow_color(v_world) * SNOW_FILL * snow;
	ROUGHNESS = 0.9;
}
