shader_type spatial;
// Far stage of a building in one surface: vertex alpha = emission strength / energy_scale,
// UV2.x = kind (0 vertex color linear, 1 facade texture, 2 material color sRGB).
render_mode cull_back;
#include "res://assets/shaders/window_life.gdshaderinc"
#include "res://assets/shaders/city_look.gdshaderinc"
#include "res://assets/shaders/weather_snow.gdshaderinc"
#include "res://assets/shaders/entrance_light.gdshaderinc"

uniform float energy_scale = 4.0;
// Far never glows brighter than near (otherwise light balls around roof lights on the switch).
uniform float max_energy = 0.9;
// Neon (energy from 1.5 up) may, and windows follow the near stage.
uniform float neon_max = 0.875;
uniform float window_level = 0.42;
const float NEON_FROM = 1.5;
// Strength of neon in the facade texture, and how much a dim texel of it may be lifted.
const float NEON_PEAK = 1.2;
const float NEON_LIFT = 3.5;
// Glass of plain color (v_energy), above the shops at street level (m), as in the near stage.
const vec2 GLASS = vec2(0.04, 0.4);
const float SHOP_TOP = 3.2;
const float PALE = 0.5;
// Match with the near stage, per model (linear).
uniform vec3 gain = vec3(1.0);
// Baked facade windows still carry the cyan/pink GLB panes: pull their light
// toward the homely window tone of the near stage, keeping the brightness.
uniform vec3 home_window : source_color = vec3(1.0, 0.81, 0.52);
uniform float home_shift = 0.85;
// 1: neon in the facade texture keeps its own colour and strength (very tall houses).
uniform float keep_neon = 0.0;
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
// Rooms behind the windows (WindowCells): number along each side, lowest storey and flats.
uniform sampler2D rooms_tex : filter_nearest, repeat_disable, hint_default_black;
uniform float rooms_rule = 0.0;
const vec2 ROOMS = vec2(0.25, 256.0);
// Darker texels are wall, where nothing switches.
const float WINDOW_FROM = 0.02;
uniform sampler2D emission_tex : source_color, filter_nearest_mipmap, repeat_enable;

varying float v_energy;
varying vec3 v_world;
varying vec3 v_normal;
varying vec3 v_model;
varying vec3 v_side;
varying flat vec3 v_place;
// Side of the house, its lowest living storey (-1 = none) and whether flats are there.
varying flat vec3 v_rooms;
varying float v_along;
// As in building_merged.gdshader.
varying flat vec4 v_lamps;
// The far stage has no door leaves: its doorways glow like the panes in them.
const vec3 DOORWAY = vec3(0.45, 0.6, 2.2);
uniform float doorway_level = 0.3;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_model = VERTEX;
	v_side = NORMAL;
	v_place = MODEL_MATRIX[3].xyz;
	bool along_z = abs(NORMAL.x) > abs(NORMAL.z);
	float face = along_z ? step(NORMAL.x, 0.0) : 2.0 + step(NORMAL.z, 0.0);
	v_rooms = vec3(face, floor((rooms_rule - 1.0) * 0.5), mod(rooms_rule - 1.0, 2.0));
	v_along = (along_z ? VERTEX.z : VERTEX.x) / ROOMS.x + 0.5 * ROOMS.y;
	v_lamps = INSTANCE_CUSTOM;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float energy = COLOR.a * energy_scale;
	v_energy = energy >= NEON_FROM ? min(energy, neon_max) : min(energy, max_energy) * window_level;
	if (UV2.x > 1.5) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

// How much [light] has the colour of a neon tube: turquoise, pink and green, or deep red and
// orange. Windows, warm or white, have none.
float neon_of(vec3 light, float peak) {
	float cold = max(light.g - light.r, light.b - light.g) / max(peak, 0.001);
	float hot = (light.r - light.g) / max(peak, 0.001);
	return max(smoothstep(0.35, 0.6, cold), smoothstep(0.65, 0.8, hot));
}

// Light of the lamps over the entrances and of the panes in their doors.
vec3 entrances(vec3 wall) {
	vec3 light = vec3(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 lamp = i == 0 ? v_lamps.xy : v_lamps.zw;
		vec3 to_lamp = vec3(lamp.x, ENTRANCE_UP + 0.25, lamp.y) - v_model;
		if (dot(lamp, lamp) == 0.0 || length(to_lamp) > ENTRANCE_REACH) {
			continue;
		}
		light += wall * entrance_light(to_lamp, normalize(v_side));
		vec2 beside = abs(to_lamp.xz);
		bool open = min(beside.x, beside.y) < DOORWAY.x && max(beside.x, beside.y) < 1.3;
		bool dark = max(wall.r, max(wall.g, wall.b)) < 0.02;
		if (open && dark && v_model.y > DOORWAY.y && v_model.y < DOORWAY.z) {
			light += entrance_warm * doorway_level;
		}
	}
	return light;
}

void fragment() {
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		ALBEDO = texture(albedo_tex, UV).rgb;
		vec3 light = texture(emission_tex, UV).rgb;
		float peak = max(light.r, max(light.g, light.b));
		EMISSION = mix(light, home_window * peak, home_shift) * v_energy;
		if (peak > WINDOW_FROM && v_rooms.y <= -0.5) {
			EMISSION = ck_storey(EMISSION, v_model.y, v_place.xz);
		} else if (peak > WINDOW_FROM && v_model.y > v_rooms.y * WL_STOREY) {
			ivec2 at = ivec2(int(clamp(v_along, 0.0, ROOMS.y - 1.0)), int(v_rooms.x + 0.5));
			float cell = floor(texelFetch(rooms_tex, at, 0).r * 255.0 + 0.5);
			if (cell > 0.5) {
				vec3 room = wl_room(cell, floor(v_rooms.x + 0.5), v_model.y, v_place);
				EMISSION = window_life(EMISSION, room, v_rooms.z > 0.5, TIME);
				EMISSION = ck_window(EMISSION, room, v_place.xz);
			}
		} else if (peak > WINDOW_FROM && min(light.r, min(light.g, light.b)) > peak * PALE) {
			EMISSION = ck_below(EMISSION, v_place.xz);  // panes, not the signs of the shops
		}
		if (keep_neon > 0.0) {
			// A tube is thinner than a texel and dim with the wall around it: up to its near strength.
			vec3 tube = light * min(NEON_PEAK / max(peak, 0.001), NEON_LIFT);
			EMISSION = mix(EMISSION, tube, keep_neon * neon_of(light, peak));
		}
		ROUGHNESS = 0.9;
	} else {
		ALBEDO = COLOR.rgb;
		EMISSION = COLOR.rgb * v_energy;
		if (v_energy > GLASS.x && v_energy < GLASS.y && v_model.y > SHOP_TOP) {
			EMISSION = ck_storey(EMISSION, v_model.y, v_place.xz);
		}
		ROUGHNESS = 0.9;
	}
	ALBEDO *= ck_shade(v_model.y, v_normal.y);
	ALBEDO = ck_wall(ALBEDO, v_place.xz);
	EMISSION += entrances(ALBEDO);
	ALBEDO *= gain;
	ALBEDO = mix(ALBEDO, SNOW_WHITE, snow_amount(v_world, v_normal));
	EMISSION *= min(gain, vec3(1.0));
}
