// Merged plain surface of flattened GLB models (street furniture, street
// trees): vertex color as albedo, matte. With snow: tree crowns (green
// dominant vertex colors) get caps on their upper faces, everything else snow
// on faces pointing up (bench seats, bin lids, roofs of kiosks).
shader_type spatial;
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
	float snow = mix(snow_amount(v_world, face), snow_foliage(v_world, face, 1.0, 0.1), foliage);
	ALBEDO = mix(base, snow_color(v_world), snow);
	EMISSION = snow_color(v_world) * SNOW_FILL * snow;
	ROUGHNESS = 0.9;
}
