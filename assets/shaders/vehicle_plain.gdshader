// Wheels of the AI cars ([VehicleWheels]) and parked cars ([ParkedCarBake]): like
// vehicle_body.gdshader without paint, damage and dents per instance. Many cars share one
// mesh or batch here, and a part must never be dented by values of another car.
shader_type spatial;

uniform bool leuchtend = false;

#include "res://assets/shaders/lamp_light.gdshaderinc"

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	vec3 own = srgb_to_linear(COLOR.rgb);
	ALBEDO = own;
	if (leuchtend) {
		EMISSION = own * UV.x;
		ROUGHNESS = 0.6;
	} else {
		ROUGHNESS = mix(0.9, 0.25, UV.y);
		EMISSION = own * lamp_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
}
