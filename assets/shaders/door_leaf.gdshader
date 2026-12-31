// Leaf of an entrance door ([DoorLeaf]): a home has a wooden leaf with a window to the lit
// hallway, a shop a glass door to its lit room. UV = place on the leaf (0..1), UV2 = its size (m),
// COLOR.r = distance from the middle of the entrance ((m + 4) / 8), COLOR.a = 1 outside.
// From inside the panes are left out, so one looks through them onto the street.
shader_type spatial;
render_mode cull_disabled;
#include "res://assets/shaders/shop_room.gdshaderinc"
#include "res://assets/shaders/entrance_light.gdshaderinc"

uniform vec3 leaf_color : source_color;
uniform vec3 metal_color : source_color;
uniform vec3 hall_wall : source_color;
// 0 wooden leaf of a home, 1 glass door.
uniform float glazed = 0.0;
// See shop_room.gdshaderinc; from 2 on the hallway.
uniform float room_kind = 0.0;
uniform float pane_level = 1.0;
// 1 while the real room behind the leaf is loaded: no picture, one looks through the pane.
uniform float clear = 0.0;
const float HALL_DEEP = 3.6;
const float HALL_HALF = 0.95;
const float HALL_UP = 2.6;
const float PIXEL = 0.025;

varying vec3 v_ray;
varying vec3 v_normal;
varying float v_middle;

void vertex() {
	v_ray = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD) * mat3(MODEL_MATRIX);
	v_normal = NORMAL;
	v_middle = COLOR.r * 8.0 - 4.0;
}

// Hallway behind the leaf: x from its middle, y above the threshold.
vec3 hall_room(vec2 at, vec2 slope) {
	vec2 wall = at + slope * HALL_DEEP;
	float to_side = abs(slope.x) < 0.001 ? 99.0 : (HALL_HALF * sign(slope.x) - at.x) / slope.x;
	float to_floor = slope.y < -0.001 ? -at.y / slope.y : 99.0;
	float to_top = slope.y > 0.001 ? (HALL_UP - at.y) / slope.y : 99.0;
	float deep = min(HALL_DEEP, max(0.0, min(to_side, min(to_floor, to_top))));
	vec3 warm = entrance_warm * mix(0.62, 0.42, deep / HALL_DEEP);
	vec2 there = at + slope * deep;
	if (deep == to_floor) {
		vec2 tile = floor(vec2(there.x, deep) / 0.3);
		return warm * hall_wall * mix(0.35, 0.75, mod(tile.x + tile.y, 2.0));
	}
	if (deep == to_top) {
		return warm * mix(0.7, 1.9, 1.0 - smoothstep(0.18, 0.24, length(vec2(there.x, deep - 1.6))));
	}
	if (deep < HALL_DEEP) {
		return warm * hall_wall * (there.y < 1.0 ? 0.55 : 0.85);
	}
	// Stairs up on the back wall.
	float stair = floor((there.x + HALL_HALF) / 0.28) * 0.18 + 0.18;
	float step_edge = step(there.y, stair) * step(-0.65, there.x);
	return warm * hall_wall * mix(there.y < 1.0 ? 0.6 : 0.95, 0.38, step_edge);
}

// Distance of [p] to the edge of the box from [low] to [high], positive inside.
float inside(vec2 p, vec2 low, vec2 high) {
	vec2 d = min(p - low, high - p);
	return min(d.x, d.y);
}

void fragment() {
	vec2 size = UV2;
	vec2 at = UV * size;
	bool front = COLOR.a > 0.75;
	bool face = COLOR.a > 0.25;
	float frame = glazed > 0.5 ? 0.075 : 0.17;
	vec2 low = vec2(frame, glazed > 0.5 ? 0.2 : 1.05);
	float pane = inside(at, low, size - vec2(frame, glazed > 0.5 ? 0.09 : 0.2));
	if (glazed < 0.5) {
		// Bars of the window.
		vec2 middle = abs(at - vec2(size.x * 0.5, (low.y + size.y - 0.2) * 0.5));
		pane = min(pane, min(middle.x, middle.y) - 0.018);
	}
	vec3 normal = v_normal;
	vec3 look = metal_color;
	float shine = 0.35;
	if (face && pane > 0.0) {
		if (!front || clear > 0.5) {
			discard;
		}
		float into = max(-v_ray.z, 0.12 * length(v_ray));
		vec2 slope = v_ray.xy / into;
		vec2 from = vec2(at.x - size.x * 0.5 + v_middle, at.y);
		vec3 room = room_kind > 1.5 ? hall_room(from, slope)
				: shop_room(from + vec2(0.0, 0.25), slope, length(v_ray), max(room_kind, 0.0));
		EMISSION = room * pane_level * mix(0.75, 1.0, smoothstep(0.0, 0.03, pane));
		ALBEDO = vec3(0.01);
		ROUGHNESS = 0.05;
	} else {
		if (glazed < 0.5) {
			look = leaf_color;
			vec2 cell = floor(at / PIXEL);
			float grain = shop_hash(vec2(cell.x, floor(cell.y / 7.0 + shop_hash(vec2(cell.x, 3.0)) * 7.0)));
			look *= 0.82 + 0.36 * grain;
			shine = 0.7;
			if (face) {
				// Two raised panels below the window, a brass plate at the foot, a dark groove at the pane.
				float half_x = abs(at.x - size.x * 0.5);
				float panel = inside(vec2(half_x, at.y), vec2(0.03, 0.27), vec2(size.x * 0.5 - 0.13, 0.95));
				look *= mix(1.0, 0.45, smoothstep(0.02, 0.0, abs(panel)));
				look *= panel > 0.02 ? 1.18 : 1.0;
				look *= pane > -0.02 ? 0.5 : 1.0;
				if (at.y < 0.16 && at.y > 0.02) {
					look = metal_color;
					shine = 0.3;
				}
			}
		} else if (pane > -0.012 && face) {
			look *= 0.4;
		}
		ALBEDO = look;
		ROUGHNESS = shine;
		vec3 lamp = vec3(size.x * 0.5 - at.x - v_middle, ENTRANCE_UP - at.y, ENTRANCE_OUT);
		EMISSION = look * entrance_light(front ? lamp : vec3(9.0), normal);
	}
}
