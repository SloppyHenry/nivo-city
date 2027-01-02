// Facade of a high-rise as a MultiMesh instance. The windows are generated
// procedurally from world coordinates (2 px per meter, a window on every other
// pixel). Instance color = facade color; INSTANCE_CUSTOM:
// r = window seed, g = luminance, b = 1 if all windows are lit.
shader_type spatial;
#include "res://assets/shaders/window_life.gdshaderinc"
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform vec3 window_warm : source_color;
uniform vec3 window_cool : source_color;
uniform vec3 window_magenta : source_color;
uniform vec3 window_dark : source_color;
uniform vec3 roof_color : source_color;
uniform float window_energy = 1.25;
uniform float pixels_per_meter = 2.0;
// Distant windows: Godot's fog dims the glow less than the fog of the
// look reference. Between haze_start and haze_end the strength drops to haze_floor.
uniform float haze_start = 70.0;
uniform float haze_end = 260.0;
uniform float haze_floor = 0.35;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 custom;
varying vec3 base_color;
varying float view_dist;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	custom = INSTANCE_CUSTOM;
	base_color = srgb_to_linear(COLOR.rgb);
	// The distance from the city center stands in for the distance to the camera, as in the look reference.
	view_dist = length(world_pos.xyz);
}

void fragment() {
	ROUGHNESS = 0.9;
	if (world_normal.y > 0.5) {
		ALBEDO = snow_on(roof_color, world_pos, world_normal);
	} else {
		bool side_x = abs(world_normal.x) > 0.5;
		vec2 coord = (side_x ? world_pos.zy : world_pos.xy) * pixels_per_meter;
		vec2 pixel = floor(coord);
		bool is_window = mod(pixel.x, 2.0) < 0.5 && mod(pixel.y, 2.0) < 0.5;
		vec2 cell = floor(pixel * 0.5) + world_normal.xz * 17.0 + custom.r;
		bool lit = custom.b > 0.5 || hash(cell) < custom.g;
		ALBEDO = base_color;
		if (is_window) {
			ALBEDO = window_dark;
			if (lit) {
				float pick = hash(cell + 7.31);
				vec3 tint = pick < 0.45 ? window_warm : (pick < 0.8 ? window_cool : window_magenta);
				float bright = 0.35 + 0.65 * hash(cell + 3.17);
				float far = clamp(1.0 - (view_dist - haze_start) / (haze_end - haze_start), haze_floor, 1.0);
				EMISSION = tint * bright * window_energy * far;
				EMISSION = window_life(EMISSION, vec3(cell, world_normal.x * 3.0 + world_normal.z), false, TIME);
			}
		}
	}
}
