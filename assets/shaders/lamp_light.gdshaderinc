// Light of the street lamps on things below them (LampLight): the light spot of a lamp is drawn on
// the ground only, and the real lamp lights are weak. A grid holds the lamps around every place.
#include "res://assets/shaders/car_light.gdshaderinc"

global uniform sampler2D lamp_cells : filter_nearest, repeat_disable;
// Corner of the grid (x, z), edge of a cell (m), cells per row (0 = no lamps).
global uniform vec4 lamp_grid;

// As LampLight: lamps per cell, reach (m).
const int LAMPS_PER_CELL = 4;
const float LAMP_REACH = 6.5;
const float LAMP_HEAD = 4.6;
const float LAMP_STRENGTH = 1.2;
// Share that reaches faces turned away from the lamp, thrown back by the bright ground.
const float LAMP_BOUNCE = 0.25;
// Light of the whole street on paint that no lamp faces, so that its color can still be told.
const float LAMP_CITY = 0.13;

vec3 lamps_above(vec3 p, vec3 n) {
	if (street_light_grid.z > 0.5) {
		return street_light(p, n, vec3(0.0, 1.0, 0.0), 1.0, 0.0).spread * SL_VEHICLE;
	}
	ivec2 cell = ivec2(floor((p.xz - lamp_grid.xy) / lamp_grid.z));
	int width = int(lamp_grid.w);
	if (width == 0 || cell.x < 0 || cell.y < 0 || cell.x >= width) {
		return vec3(0.0);
	}
	vec3 sum = vec3(0.0);
	if (cell.y >= textureSize(lamp_cells, 0).y) {
		return sum;
	}
	for (int i = 0; i < LAMPS_PER_CELL; i++) {
		vec4 lamp = texelFetch(lamp_cells, ivec2(cell.x * LAMPS_PER_CELL + i, cell.y), 0);
		if (lamp.w <= 0.0) {
			break;
		}
		float up = p.y - lamp.y;
		float d = length(p.xz - lamp.xz) / LAMP_REACH;
		if (d >= 1.0 || up < -1.0 || up > LAMP_HEAD) {
			continue;
		}
		float fade = (1.0 - d * d) * (1.0 - d * d) * (1.0 - 0.45 * d);
		vec3 to_head = normalize(vec3(lamp.x, lamp.y + LAMP_HEAD, lamp.z) - p);
		float facing = mix(max(dot(n, to_head), 0.0), 1.0, LAMP_BOUNCE);
		int c = int(lamp.w);
		vec3 tint = vec3(float(c >> 16), float((c >> 8) & 255), float(c & 255)) / 255.0;
		sum += tint * tint * (fade * facing * LAMP_STRENGTH);
	}
	return sum;
}

// Of the lamps and the other cars; p and n in the world.
vec3 lamp_light(vec3 p, vec3 n) {
	vec3 cars = car_light(p, n, vec3(0.0, 1.0, 0.0), 1.0, 0.0).spread;
	float city = car_light_grid.z > 0.5 ? LAMP_CITY * (0.75 + 0.25 * n.y) : 0.0;
	return cars * SL_VEHICLE + lamps_above(p, n) + city;
}
