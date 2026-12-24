shader_type spatial;
render_mode unshaded, shadows_disabled;
// Glowing face of a stage lamp. Instance color = light, alpha = brightness; custom data holds
// up to twelve single lights, three with eight steps each per number (frame.rs, pack).

// Lights side by side along UV.x.
uniform int fields = 1;
uniform float energy = 3.0;
uniform float off = 0.02;

varying flat vec4 packed;

void vertex() {
	packed = INSTANCE_CUSTOM;
}

void fragment() {
	int k = clamp(int(UV.x * float(fields)), 0, 11);
	float three = packed[k / 3];
	float field = mod(floor(three / pow(8.0, float(k % 3)) + 0.001), 8.0) / 7.0;
	float bright = COLOR.a * field;
	vec3 white_core = mix(COLOR.rgb, vec3(1.0), 0.35 * bright);
	ALBEDO = white_core * (off + energy * bright);
}
