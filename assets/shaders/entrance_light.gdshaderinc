// Warm light of the lamps over the entrances of a house on its own wall, step and door leaves.
// Computed in the material of the house: no light source, no extra draw call.

// NeonPalette.LAMP_WARM; far stages are stored with their material and keep this value.
uniform vec3 entrance_warm : source_color = vec3(1.0, 0.8, 0.522);
uniform float entrance_power = 1.5;
// Lamp above the threshold and in front of the wall (m), reach of its light.
const float ENTRANCE_UP = 2.45;
const float ENTRANCE_OUT = 0.5;
const float ENTRANCE_REACH = 3.4;

// Light at a place seen from the lamp as [to_lamp] (m) on a face with [normal].
vec3 entrance_light(vec3 to_lamp, vec3 normal) {
	float far = length(to_lamp);
	if (far > ENTRANCE_REACH) {
		return vec3(0.0);
	}
	float facing = clamp(dot(normal, to_lamp / max(far, 0.05)) * 0.8 + 0.2, 0.0, 1.0);
	float fade = 1.0 - smoothstep(ENTRANCE_REACH * 0.35, ENTRANCE_REACH, far);
	return entrance_warm * entrance_power * facing * fade / (1.0 + far * far * 0.8);
}
