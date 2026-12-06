// Glowing voxels: the vertex color (sRGB) is converted to linear and multiplied
// by the HDR energy so the WorldEnvironment glow picks it up.
shader_type spatial;
render_mode unshaded;

uniform float energy = 3.0;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	ALBEDO = srgb_to_linear(COLOR.rgb) * energy;
}
