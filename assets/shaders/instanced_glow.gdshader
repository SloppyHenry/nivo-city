// Leuchtende MultiMesh-Instanzen (Neonkanten, Blinklichter). Instanzfarbe in
// sRGB × Energie. Mit cycle > 0 blinkt jede Instanz: an für on_time Sekunden
// pro Zyklus, versetzt um INSTANCE_CUSTOM.r; aus = Farbe × off_factor.
shader_type spatial;
render_mode unshaded;

uniform float energy = 2.2;
uniform float cycle = 0.0;
uniform float on_time = 0.0;
uniform float off_factor = 0.07;

varying float phase;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	phase = INSTANCE_CUSTOM.r;
}

void fragment() {
	float level = energy;
	if (cycle > 0.0 && mod(TIME + phase, cycle) >= on_time) {
		level = off_factor;
	}
	ALBEDO = srgb_to_linear(COLOR.rgb) * level;
}
