// Neonschild als Leuchtkasten: dunkler Feld, Neonrand vorne und hinten,
// Neonfarbe auf den Seitenflächen. Instanzfarbe = Neonfarbe,
// INSTANCE_CUSTOM = xyz Normal des Schilds, a = Flackerphase (0 = kein Flackern).
shader_type spatial;
render_mode unshaded;

uniform vec3 panel_color = vec3(0.0);
uniform float border_energy = 2.6;
uniform float side_energy = 1.6;
uniform float border_width = 0.08;
uniform float border_height = 0.14;
uniform float cycle = 0.0;
uniform float window = 0.0;
uniform float rate = 0.0;
uniform float off_factor = 0.25;

varying vec3 world_normal;
varying vec4 custom;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 neon = srgb_to_linear(COLOR.rgb);
	bool panel_face = abs(dot(world_normal, custom.xyz)) > 0.5;
	bool frame = UV.x < border_width || UV.x > 1.0 - border_width
		|| UV.y < border_height || UV.y > 1.0 - border_height;

	float level = 1.0;
	float local = mod(TIME + custom.a, cycle);
	if (custom.a > 0.0 && cycle > 0.0 && local > cycle - window) {
		level = mod(floor(local * rate), 2.0) < 0.5 ? 1.0 : off_factor;
	}

	ALBEDO = srgb_to_linear(panel_color);
	if (panel_face) {
		EMISSION = neon * border_energy * (frame ? level : 0.0);
	} else {
		ALBEDO = neon * side_energy;
	}
}
