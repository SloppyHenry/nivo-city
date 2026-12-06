shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Street far stage: asphalt, glowing edges and center line (UV.x = 1 = glows).

uniform float energy = 1.4;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * UV.x * energy;
}
