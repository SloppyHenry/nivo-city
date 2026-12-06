shader_type spatial;
// Far stage of a building in one surface: vertex alpha = emission strength / energy_scale,
// UV2.x = kind (0 vertex color linear, 1 facade texture, 2 material color sRGB).
render_mode cull_disabled;

uniform float energy_scale = 4.0;
// Far never glows brighter than near (otherwise light balls around roof lights on the switch).
uniform float max_energy = 0.9;
// Match with the near stage, per model (linear).
uniform vec3 gain = vec3(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_nearest_mipmap, repeat_enable;

varying float v_energy;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	v_energy = min(COLOR.a * energy_scale, max_energy);
	if (UV2.x > 1.5) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		ALBEDO = texture(albedo_tex, UV).rgb;
		EMISSION = texture(emission_tex, UV).rgb * v_energy;
		ROUGHNESS = 0.9;
	} else {
		ALBEDO = COLOR.rgb;
		EMISSION = COLOR.rgb * v_energy;
		ROUGHNESS = 0.9;
	}
	ALBEDO *= gain;
	EMISSION *= min(gain, vec3(1.0));
}
