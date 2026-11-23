shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Fernstufe der Straßen: Asphalt, leuchtende Kanten und Mittellinie (UV.x = 1 = leuchtet).

uniform float energy = 1.4;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * UV.x * energy;
}
