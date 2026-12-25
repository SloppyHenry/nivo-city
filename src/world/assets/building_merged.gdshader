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

// Panes of a shop (SurfaceMerger.SHOP_ENERGY): behind them stand a counter and a wall of shelves,
// found along the line of sight, so they shift like a real room. Metres.
uniform vec3 shop_warm : source_color;
uniform vec3 shop_wood : source_color;
const vec2 SHOP = vec2(0.86, 0.94);
const float SHOP_COUNTER = 1.3;
const float SHOP_DEEP = 3.2;
const float SHOP_FLOOR = 0.25;
const float SHOP_CEILING = 2.95;
const float SHOP_SHELF = 0.5;
const vec2 SHOP_FADE = vec2(16.0, 32.0);

// Tiles of the outside walls (FacadeTiles): layer + 1 of the walls in UV.x, of the tops in UV.y, laid
// over the model in metres. Red light, green height, blue and alpha normal.
uniform sampler2DArray tiles_small : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tiles_big : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int tiles_small_count = 26;
// How deep the joints of each layer look from nearby (m).
uniform float tile_depth[28];
uniform float tile_small_m = 2.0;
uniform float tile_big_m = 8.0;
// Mean of all tiles (linear): dividing by it keeps the colour of the wall.
uniform float tile_mean = 0.604;
uniform float tile_relief = 1.7;
// Off only to measure what the tiles cost.
uniform bool tiles_on = true;
const int DEPTH_STEPS = 14;
const vec2 DEPTH_FADE = vec2(9.0, 16.0);

varying float v_energy;
varying vec3 v_model;
varying vec3 v_ray;
varying flat vec2 v_shift;
varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_energy = COLOR.a * energy_scale;
	v_model = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_ray = (v_world - CAMERA_POSITION_WORLD) * mat3(MODEL_MATRIX);
	// Big tiles start elsewhere on every house, in steps of a brick.
	vec2 seat = floor(MODEL_MATRIX[3].xz * 4.0);
	v_shift = floor(fract(sin(vec2(dot(seat, vec2(12.99, 78.23)), dot(seat, vec2(39.35, 11.14)))) * 4375.85) * 32.0) * 0.25;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

float shop_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Light from the room behind the pane at [at] (x along the wall, y up); [slope] = way per metre in.
vec3 shop_room(vec2 at, vec2 slope, float away) {
	vec3 mean = shop_warm * 0.2;
	float blur = smoothstep(SHOP_FADE.x, SHOP_FADE.y, away);
	if (blur >= 1.0) {
		return mean;
	}
	vec2 wall = at + slope * SHOP_DEEP;
	vec2 near = at + slope * SHOP_COUNTER;
	vec3 seen;
	if (near.y < 1.2 && fract(near.x / 6.0) < 0.6) {
		seen = mix(shop_wood * 1.6, shop_warm * 0.3, step(1.12, near.y));
	} else if (wall.y > SHOP_CEILING) {
		float deep = (SHOP_CEILING - at.y) / max(slope.y, 0.001);
		vec2 lamp = fract(vec2(at.x + slope.x * deep, deep) / vec2(1.6, 1.1)) - 0.5;
		seen = shop_warm * mix(0.22, 1.0, 1.0 - smoothstep(0.1, 0.16, length(lamp)));
	} else if (wall.y < SHOP_FLOOR) {
		seen = shop_wood * 2.2;
	} else {
		float row = (wall.y - SHOP_FLOOR) / SHOP_SHELF;
		vec2 place = vec2(floor(wall.x / 0.17), floor(row));
		float pick = shop_hash(place);
		float up = fract(row);
		float gap = step(0.12, fract(wall.x / 0.17));
		float ware = gap * step(0.12, up) * step(up, 0.35 + 0.45 * pick) * step(0.15, fract(pick * 7.0));
		seen = shop_warm * 0.14;
		seen = mix(seen, shop_warm * mix(vec3(0.45, 0.22, 0.1), vec3(0.4), fract(pick * 13.0)), ware);
		seen = mix(shop_wood * 2.5, seen, step(0.12, up));
	}
	return mix(seen, mean, blur);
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
			float size = big ? tile_big_m : tile_small_m;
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
	if (v_energy > SHOP.x && v_energy < SHOP.y) {
		vec3 flat_side = abs(cross(dFdx(v_model), dFdy(v_model)));
		bool along_z = flat_side.x > flat_side.z;
		float into = max(abs(along_z ? v_ray.x : v_ray.z), 0.12 * length(v_ray));
		vec2 way = vec2(along_z ? v_ray.z : v_ray.x, v_ray.y) / into;
		EMISSION = shop_room(vec2(along_z ? v_model.z : v_model.x, v_model.y), way, length(v_ray));
		ALBEDO *= 0.1;
	} else if (window) {
		EMISSION = window_life(EMISSION, wl_room(v_world), TIME);
	}
	ROUGHNESS = window ? 0.04 : 0.9;
}
