shader_type spatial;
// Ein Material für alle Flächen eines Gebäudes: Vertex-Alpha = Leuchtstärke / energy_scale.
render_mode cull_disabled;

uniform float energy_scale = 4.0;

varying float v_energy;

void vertex() {
	v_energy = COLOR.a * energy_scale;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * v_energy;
	bool window = v_energy > 0.1 && v_energy < 1.5;
	ROUGHNESS = window ? 0.04 : 0.9;
}
