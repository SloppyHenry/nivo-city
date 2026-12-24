shader_type spatial;
// One material for all surfaces of a building: vertex alpha = emission strength / energy_scale.
render_mode cull_disabled;
#include "res://assets/shaders/window_life.gdshaderinc"
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform float energy_scale = 4.0;
// Foliage (green-dominant vertex colors, e.g. street trees in the kit): green
// under the pink-violet city light turns grey, so it takes less of that light
// and glows faintly in its own color, like the dark green crowns of the look
// references.
uniform float foliage_lit_share = 0.3;
uniform float foliage_self_light = 0.16;
// Brightest emission channel: above it the tonemapper turns warm windows and
// shop fronts pure white. Scaling the whole color down keeps its hue.
uniform float emission_peak = 1.1;
// The same for neon (energy from 1.5 up), so signs and tubes stand out against windows,
// and the overall strength of both.
uniform float neon_peak = 1.25;
uniform float window_level = 0.42;
const float NEON_FROM = 1.5;

varying float v_energy;
varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_energy = COLOR.a * energy_scale;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float green = COLOR.g - max(COLOR.r, COLOR.b);
	float foliage = clamp(green * 6.0, 0.0, 1.0) * step(v_energy, 0.05);
	ALBEDO = COLOR.rgb * mix(1.0, foliage_lit_share, foliage);
	vec3 glow = COLOR.rgb * (v_energy + foliage * foliage_self_light);
	float peak = max(glow.r, max(glow.g, glow.b));
	bool neon = v_energy >= NEON_FROM;
	EMISSION = glow * min(1.0, (neon ? neon_peak : emission_peak) / max(peak, 0.0001));
	EMISSION *= neon ? 1.0 : window_level;
	// Foliage gets its snow as cushions (SnowCaps), not painted on.
	float snow = snow_amount(v_world, v_normal) * (1.0 - foliage);
	snow *= step(v_energy, 0.1);
	ALBEDO = mix(ALBEDO, snow_color(v_world), snow);
	EMISSION = EMISSION * (1.0 - snow) + snow_color(v_world) * SNOW_FILL * snow;
	bool window = v_energy > 0.1 && v_energy < 1.5;
	if (window) {
		EMISSION = window_life(EMISSION, wl_room(v_world), TIME);
	}
	ROUGHNESS = window ? 0.04 : 0.9;
}
