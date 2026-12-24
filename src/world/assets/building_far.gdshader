shader_type spatial;
// Far stage of a building in one surface: vertex alpha = emission strength / energy_scale,
// UV2.x = kind (0 vertex color linear, 1 facade texture, 2 material color sRGB).
render_mode cull_disabled;
#include "res://assets/shaders/window_life.gdshaderinc"
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform float energy_scale = 4.0;
// Far never glows brighter than near (otherwise light balls around roof lights on the switch).
uniform float max_energy = 0.9;
// Neon (energy from 1.5 up) may, and windows follow the near stage.
uniform float neon_max = 0.875;
uniform float window_level = 0.42;
const float NEON_FROM = 1.5;
// Match with the near stage, per model (linear).
uniform vec3 gain = vec3(1.0);
// Baked facade windows still carry the cyan/pink GLB panes: pull their light
// toward the homely window tone of the near stage, keeping the brightness.
uniform vec3 home_window : source_color = vec3(1.0, 0.81, 0.52);
uniform float home_shift = 0.85;
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_nearest_mipmap, repeat_enable;

varying float v_energy;
varying vec3 v_world;
varying vec3 v_normal;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float energy = COLOR.a * energy_scale;
	v_energy = energy >= NEON_FROM ? min(energy, neon_max) : min(energy, max_energy) * window_level;
	if (UV2.x > 1.5) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		ALBEDO = texture(albedo_tex, UV).rgb;
		vec3 light = texture(emission_tex, UV).rgb;
		float peak = max(light.r, max(light.g, light.b));
		EMISSION = mix(light, home_window * peak, home_shift) * v_energy;
		EMISSION = window_life(EMISSION, wl_room(v_world), TIME);
		ROUGHNESS = 0.9;
	} else {
		ALBEDO = COLOR.rgb;
		EMISSION = COLOR.rgb * v_energy;
		ROUGHNESS = 0.9;
	}
	ALBEDO *= gain;
	ALBEDO = mix(ALBEDO, SNOW_WHITE, snow_amount(v_world, v_normal));
	EMISSION *= min(gain, vec3(1.0));
}
