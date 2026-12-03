shader_type spatial;
// Wie building_merged.gdshader. Nur die INNENSEITE der Fenster (Rückseite,
// Leuchtstärke 0,1–1,5) ist klares Glas: Wer im Gebäude steht, sieht hinaus.
// Von außen (Vorderseite) ist alles wie im Stadt-Shader. Nur gesetzt, solange
// die Figur im Gebäude steht (GI.7).
render_mode cull_disabled, depth_draw_opaque;

uniform float energy_scale = 4.0;
uniform float glass_alpha = 0.18;

varying float v_energy;

void vertex() {
	v_energy = COLOR.a * energy_scale;
}

void fragment() {
	bool window = v_energy > 0.1 && v_energy < 1.5 && !FRONT_FACING;
	ALBEDO = window ? COLOR.rgb * 0.3 : COLOR.rgb;
	EMISSION = window ? vec3(0.0) : COLOR.rgb * v_energy;
	ROUGHNESS = window ? 0.04 : 0.9;
	ALPHA = window ? glass_alpha : 1.0;
}
