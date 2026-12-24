// Neon tubes on houses (CityNeon): a unit box per tube, x = along the tube. Instance color in
// sRGB, INSTANCE_CUSTOM.g = 0 steady, else phase of a slow swell.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float energy = 1.2;
// 0 = no swelling at all (option against flashing light).
uniform float swell = 1.0;
// A tube never gets thinner than this share of its distance, so it neither breaks into dots
// nor vanishes far away.
uniform float least = 0.0016;

varying vec3 light;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	float thick = length(MODEL_MATRIX[1].xyz);
	float dist = length((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz - CAMERA_POSITION_WORLD);
	float grow = max(1.0, dist * least / thick);
	VERTEX.yz *= grow;
	float phase = INSTANCE_CUSTOM.g;
	float level = 1.0 - swell * step(0.001, phase) * 0.35 * (0.5 + 0.5 * sin(TIME * 0.9 + phase * 40.0));
	// Widened tubes give the same light on a larger area.
	light = srgb_to_linear(COLOR.rgb) * energy * level / sqrt(grow);
}

void fragment() {
	ALBEDO = light;
}
