// Car body from the Blender GLBs (VehicleModels): vertex colour in sRGB.
// Plain surface: COLOR.a = 0 marks the paint (`lack` role), which takes the
// per-car instance colour; UV.y = 1 marks glass (glossier).
// Glow surface (leuchtend): COLOR = emission colour, UV.x = energy.
shader_type spatial;

uniform bool leuchtend = false;
instance uniform vec4 lack_farbe : source_color = vec4(0.5, 0.5, 0.5, 1.0);

instance uniform float schaden = 0.0;
instance uniform vec3 delle_1 = vec3(0.0);
instance uniform vec3 delle_2 = vec3(0.0);
instance uniform vec3 delle_3 = vec3(0.0);

#include "res://assets/shaders/vehicle_dents.gdshaderinc"
#include "res://assets/shaders/lamp_light.gdshaderinc"

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	if (schaden > 0.0) {
		VERTEX = dented(VERTEX, delle_1, delle_2, delle_3);
	}
}

void fragment() {
	vec3 own = srgb_to_linear(COLOR.rgb);
	if (leuchtend) {
		ALBEDO = own;
		EMISSION = own * UV.x * (1.0 - smoothstep(0.55, 1.0, schaden));
		ROUGHNESS = 0.6;
	} else {
		ALBEDO = mix(lack_farbe.rgb, own, COLOR.a);
		ROUGHNESS = mix(0.9, 0.25, UV.y);
		METALLIC = (1.0 - COLOR.a) * 0.3 * (1.0 - schaden);
		ALBEDO *= 1.0 - 0.75 * schaden;
		EMISSION = ALBEDO * lamp_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
}
