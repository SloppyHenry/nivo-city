shader_type spatial;
// Wie building_merged.gdshader, aber die Fenster (Leuchtstärke 0,1–1,5) sind
// klares, leicht getöntes Glas: Ist ein Innenraum geladen, sieht man hinein
// statt auf leuchtende Scheiben. Nur für das eine betretene Gebäude (GI.7).
render_mode cull_disabled, depth_draw_opaque;

uniform float energy_scale = 4.0;
uniform float glass_alpha = 0.18;

varying float v_energy;

void vertex() {
	v_energy = COLOR.a * energy_scale;
}

void fragment() {
	bool window = v_energy > 0.1 && v_energy < 1.5;
	ALBEDO = window ? COLOR.rgb * 0.3 : COLOR.rgb;
	EMISSION = window ? vec3(0.0) : COLOR.rgb * v_energy;
	ROUGHNESS = window ? 0.04 : 0.9;
	ALPHA = window ? glass_alpha : 1.0;
}
