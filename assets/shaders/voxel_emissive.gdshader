// Leuchtende Voxel: Vertexfarbe (sRGB) wird in linear umgerechnet und mit der
// HDR-Energie multiiziert, damit der Glow der WorldEnvironment greift.
shader_type spatial;
render_mode unshaded;

uniform float energy = 3.0;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	ALBEDO = srgb_to_linear(COLOR.rgb) * energy;
}
