// Glowing MultiMesh instances (neon edges, blinking lights). Instance color in
// sRGB × energy. With cycle > 0 every instance blinks: on for on_time seconds
// per cycle, offset by INSTANCE_CUSTOM.r; off = color × off_factor.
// With custom_level = true, INSTANCE_CUSTOM.g is the energy of each instance.
shader_type spatial;
render_mode unshaded;

uniform float energy = 2.2;
uniform float cycle = 0.0;
uniform float on_time = 0.0;
uniform float off_factor = 0.07;
uniform bool custom_level = false;

varying float phase;
varying float level_in;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	phase = INSTANCE_CUSTOM.r;
	level_in = INSTANCE_CUSTOM.g;
}

void fragment() {
	float level = custom_level ? level_in : energy;
	if (cycle > 0.0 && mod(TIME + phase, cycle) >= on_time) {
		level = off_factor;
	}
	ALBEDO = srgb_to_linear(COLOR.rgb) * level;
}
