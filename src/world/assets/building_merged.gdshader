shader_type spatial;
// One material for all surfaces of a building: vertex alpha = emission strength / energy_scale.
render_mode cull_back;
#include "res://assets/shaders/window_life.gdshaderinc"
#include "res://assets/shaders/city_look.gdshaderinc"
#include "res://assets/shaders/weather_snow.gdshaderinc"
#include "res://assets/shaders/shop_room.gdshaderinc"
#include "res://assets/shaders/shop_picture.gdshaderinc"
#include "res://assets/shaders/entrance_light.gdshaderinc"
#include "res://assets/shaders/car_light.gdshaderinc"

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

// Panes of a shop (SurfaceMerger.SHOP_ENERGY): behind them stands its room, red = its kind.
const vec2 SHOP = vec2(0.86, 0.94);

// x and z of the houses whose room is loaded (OpenRooms): their panes are gone, one looks inside.
global uniform vec4 open_rooms;

// Tiles of the outside walls (FacadeTiles): layer + 1 of the walls in UV.x, of the tops in UV.y, laid
// over the model in metres. Red light, green height, blue and alpha normal.
uniform sampler2DArray tiles_small : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tiles_big : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int tiles_small_count = 26;
// How deep the joints of each layer look from nearby (m).
uniform float tile_depth[28];
// Edge of one picture of each layer on the wall (m).
uniform float tile_size[28];
// Mean of all tiles (linear): dividing by it keeps the colour of the wall.
uniform float tile_mean = 0.604;
uniform float tile_relief = 1.7;
// Off only to measure what the tiles cost.
uniform bool tiles_on = true;
// Beyond this distance (m) the light of the street on the walls is too small to see.
const float STREET_LIGHT_TO = 110.0;
const int DEPTH_STEPS = 14;
const vec2 DEPTH_FADE = vec2(9.0, 16.0);

varying float v_energy;
varying vec3 v_model;
varying vec3 v_ray;
varying flat vec2 v_shift;
varying flat vec3 v_place;
varying vec3 v_world;
varying vec3 v_normal;
varying vec3 v_side;
// Lamps over the entrances (EntranceLamps): x and z of two places, 0 = none.
varying flat vec4 v_lamps;
// Picture of the room behind a pane of a shop, -1 = none of this house.
varying flat float v_room;

void vertex() {
	v_energy = COLOR.a * energy_scale;
	v_model = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_side = NORMAL;
	v_place = MODEL_MATRIX[3].xyz;
	v_lamps = INSTANCE_CUSTOM;
	v_ray = (v_world - CAMERA_POSITION_WORLD) * mat3(MODEL_MATRIX);
	// Big tiles start elsewhere on every house, in steps of a brick.
	vec2 seat = floor(MODEL_MATRIX[3].xz * 4.0);
	v_shift = floor(fract(sin(vec2(dot(seat, vec2(12.99, 78.23)), dot(seat, vec2(39.35, 11.14)))) * 4375.85) * 32.0) * 0.25;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_room = -1.0;
	if (v_energy > SHOP.x && v_energy < SHOP.y) {
		v_room = shop_room_at(shop_house_rooms(MODEL_MATRIX[3].xz), v_model);
		vec4 off = abs(open_rooms - MODEL_MATRIX[3].xzxz);
		if (min(max(off.x, off.y), max(off.z, off.w)) < 0.05) {
			VERTEX = vec3(0.0);
		}
	}
}

// The two directions of [p] along a face: 0 floor or roof, 1 wall along z, 2 wall along x.
vec2 along(vec3 p, int face) {
	return face == 0 ? p.xz : vec2(face == 1 ? p.z : p.x, -p.y);
}

vec4 tile(int kind, vec2 at, vec2 lx, vec2 ly) {
	if (kind < tiles_small_count) {
		return textureGrad(tiles_small, vec3(at, float(kind)), lx, ly);
	}
	return textureGrad(tiles_big, vec3(at, float(kind - tiles_small_count)), lx, ly);
}

void fragment() {
	float green = COLOR.g - max(COLOR.r, COLOR.b);
	float foliage = clamp(green * 6.0, 0.0, 1.0) * step(v_energy, 0.05);
	ALBEDO = COLOR.rgb * mix(1.0, foliage_lit_share, foliage);
	if (tiles_on && UV.x + UV.y > 0.5) {
		// The face itself decides, not its normals: they are rounded towards the edges. Slanted
		// edges of 45 degrees must not waver between two directions.
		vec3 px = dFdx(v_model);
		vec3 py = dFdy(v_model);
		vec3 side = abs(cross(px, py));
		int face = side.y > max(side.x, side.z) * 1.1 ? 0 : (side.x > side.z * 1.1 ? 1 : 2);
		int kind = int((face == 0 ? UV.y : UV.x) + 0.5) - 1;
		if (kind >= 0) {
			bool big = kind >= tiles_small_count;
			float size = tile_size[kind];
			vec2 at = (along(v_model, face) + (big ? v_shift : vec2(0.0))) / size;
			vec2 lx = along(px, face) / size;
			vec2 ly = along(py, face) / size;
			float away = length(v_ray);
			float deep = tile_depth[kind] * (1.0 - smoothstep(DEPTH_FADE.x, DEPTH_FADE.y, away));
			if (deep > 0.001) {
				float into = abs(face == 0 ? v_ray.y : (face == 1 ? v_ray.x : v_ray.z));
				vec2 way = along(v_ray, face) / max(into, 0.2 * away) * deep / size;
				float last = 0.0;
				float hit = 1.0;
				for (int i = 1; i <= DEPTH_STEPS; i++) {
					float d = float(i) / float(DEPTH_STEPS);
					float low = 1.0 - tile(kind, at + way * d, lx, ly).g;
					if (d >= low) {
						float over = d - low;
						hit = d - over / max(over + last, 0.0001) / float(DEPTH_STEPS);
						break;
					}
					last = low - d;
				}
				at += way * hit;
			}
			vec4 look = tile(kind, at, lx, ly);
			ALBEDO *= pow(look.r, 2.2) / tile_mean;
			vec2 tilt = (look.ba * 2.0 - 1.0) * tile_relief;
			float turn = sign(lx.x * ly.y - lx.y * ly.x);
			vec3 t = (dFdx(VERTEX) * ly.y - dFdy(VERTEX) * lx.y) * turn;
			vec3 b = (dFdy(VERTEX) * lx.x - dFdx(VERTEX) * ly.x) * turn;
			t = normalize(t - NORMAL * dot(t, NORMAL));
			b = normalize(b - NORMAL * dot(b, NORMAL));
			// Green points up in the pictures, the second coordinate runs down.
			NORMAL = normalize(NORMAL + t * tilt.x - b * tilt.y);
		}
	}
	ALBEDO *= ck_shade(v_model.y, v_normal.y);
	if (v_energy < 0.05) {
		ALBEDO = mix(ck_wall(ALBEDO, v_place.xz), ALBEDO, foliage);
	}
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
	if (v_room > -0.5) {
		EMISSION = shop_picture(v_room, v_model, v_ray, length(v_ray));
		ALBEDO = vec3(0.02);
	} else if (v_energy > SHOP.x && v_energy < SHOP.y) {
		vec3 flat_side = abs(cross(dFdx(v_model), dFdy(v_model)));
		bool along_z = flat_side.x > flat_side.z;
		float into = max(abs(along_z ? v_ray.x : v_ray.z), 0.12 * length(v_ray));
		vec2 way = vec2(along_z ? v_ray.z : v_ray.x, v_ray.y) / into;
		EMISSION = shop_room(vec2(along_z ? v_model.z : v_model.x, v_model.y), way, length(v_ray),
				COLOR.r);
		ALBEDO = vec3(0.02);
	} else if (window) {
		if (UV.x < -0.5) {
			// UV: room with its fraction and 2 * lowest storey + 1 (+ 1 in flats), both negative.
			float rule = floor(0.5 - UV.y) - 1.0;
			if (v_model.y > floor(rule * 0.5) * WL_STOREY) {
				vec3 out_side = abs(v_side);
				float face = out_side.x > out_side.z ? step(v_side.x, 0.0) : 2.0 + step(v_side.z, 0.0);
				vec3 room = wl_room(floor(0.001 - UV.x), face, v_model.y, v_place);
				EMISSION = window_life(EMISSION, room, mod(rule, 2.0) > 0.5, TIME);
				EMISSION = ck_window(EMISSION, room, v_place.xz);
			} else {
				EMISSION = ck_below(EMISSION, v_place.xz);
			}
		} else {
			EMISSION = ck_storey(EMISSION, v_model.y, v_place.xz);
		}
	}
	if (v_energy < 0.1 && v_model.y < ENTRANCE_UP + ENTRANCE_REACH) {
		for (int i = 0; i < 2; i++) {
			vec2 lamp = i == 0 ? v_lamps.xy : v_lamps.zw;
			if (dot(lamp, lamp) > 0.0) {
				vec3 to_lamp = vec3(lamp.x, ENTRANCE_UP + 0.25, lamp.y) - v_model;
				EMISSION += ALBEDO * entrance_light(to_lamp, normalize(v_side));
			}
		}
	}
	if (v_energy < 0.1 && street_light_grid.z + car_light_grid.z > 0.5 && length(v_ray) < STREET_LIGHT_TO) {
		vec3 wn = mat3(INV_VIEW_MATRIX) * NORMAL;
		vec3 light = street_light(v_world, wn, wn, 1.0, 0.0).spread;
		light += car_light(v_world, wn, wn, 1.0, 0.0).spread;
		EMISSION += ALBEDO * light * SL_WALL * ck_street(v_model.y);
	}
	ROUGHNESS = window ? 0.04 : 0.9;
}
