// Light of street lamps, signs, shop windows and entrance lamps on ground, walls and vehicles.
// Every surface adds it in its own color and relief, so there are no patches of light lying on
// top. A grid holds the lights around every place (StreetLight, native/rust/src/street_light).
global uniform sampler2D street_lights : filter_nearest, repeat_disable;
// Corner of the grid (x, z), columns, rows (0 = no lights).
global uniform vec4 street_light_grid;

// As in Rust: edge of a cell (m), texels per light, texels per row.
const float SL_CELL = 8.0;
const int SL_TEXELS = 3;
const int SL_WIDTH = 1024;
const float SL_LAMP = 0.0;
const float SL_TUBE = 1.0;
// Share that reaches faces turned away from a light, thrown back by its surroundings.
const float SL_BOUNCE = 0.22;
// The lamp of a room hangs so far behind its pane and above it (m).
const vec2 SL_ROOM = vec2(1.7, 0.5);
// Width of a pane between two bars, thickness of a bar (m).
const float SL_PANE = 0.8;
const float SL_BAR = 0.035;

// What a sign adds to the wall it hangs on, which has a glow of its own already (city_neon).
const float SL_OWN_WALL = 0.2;

// Strength on the dark ground, on walls and on vehicles, and of the mirrored light.
const float SL_GROUND = 6.0;
const float SL_WALL = 1.0;
const float SL_VEHICLE = 1.2;
const float SL_SHINE = 0.35;

// Signs color the ground more than their distance alone would give.
const float SL_SIGN = 1.5;
// Share of the ground's own hue in lamp light: its stones are violet, which turns amber to pink.
const float SL_HUE = 0.15;

struct StreetLight {
	vec3 spread;
	vec3 shine;
};

// What ground of this color throws back: its light and dark, hardly its hue.
// Light of the whole city on streets and sidewalks, so that they stay readable between the lamps.
const vec3 SL_CITY = vec3(0.34, 0.30, 0.31);

vec3 sl_ground(vec3 color) {
	return mix(vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), color, SL_HUE);
}

vec4 sl_texel(int i) {
	return texelFetch(street_lights, ivec2(i % SL_WIDTH, i / SL_WIDTH), 0);
}

float sl_facing(vec3 n, vec3 to) {
	return mix(max(dot(n, to), 0.0), 1.0, SL_BOUNCE);
}

// Mirrored light from direction to: long towards the eye on wet ground, as in reality.
float sl_mirror(vec3 n, vec3 eye, vec3 to, float rough) {
	float a = rough * rough;
	float h = max(dot(n, normalize(to + eye)), 0.0);
	float d = h * h * (a * a - 1.0) + 1.0;
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 5.0);
	return min(a * a / (d * d), 12.0) * (0.04 + 0.96 * edge) * max(dot(n, to), 0.0);
}

#ifdef SL_PAVING
// The same on rough stones: drawn out into streaks along the view.
float sl_streak(vec3 n, vec3 eye, vec3 to, float rough) {
	float a = rough * rough;
	vec2 wide = vec2(a * 0.7, a * 2.2);
	vec3 h = normalize(to + eye);
	vec3 side = normalize(cross(n, eye) + vec3(0.0001, 0.0, 0.0));
	vec2 off = vec2(dot(h, side), dot(h, cross(side, n))) / wide;
	float up = max(dot(h, n), 0.0);
	float d = dot(off, off) + up * up;
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 5.0);
	return min(1.0 / (wide.x * wide.y * d * d), 12.0) * (0.04 + 0.96 * edge) * max(dot(n, to), 0.0);
}
#define SL_STONES , Paving stones
#else
#define SL_STONES
#endif

// How much of the room lamp comes through a pane to p: its shape with the shadows of its bars,
// softer with every meter. at = p seen from the foot of the pane: along, up, out.
float sl_window(vec3 at, vec4 shape, out vec3 lamp) {
	lamp = vec3(0.0, shape.z + SL_ROOM.y, -SL_ROOM.x);
	float share = SL_ROOM.x / (SL_ROOM.x + max(at.z, 0.0));
	vec2 through = vec2(at.x * share, mix(lamp.y, at.y, share));
	float soft = 0.05 + 0.07 * at.z;
	vec2 inside = vec2(shape.x - abs(through.x), min(through.y - shape.y, shape.z - through.y));
	vec2 open = smoothstep(vec2(-soft), vec2(soft), inside);
	float bars = max(round(shape.x * 2.0 / SL_PANE), 1.0);
	float step_m = shape.x * 2.0 / bars;
	float off = abs(fract((through.x + shape.x) / step_m + 0.5) - 0.5) * step_m;
	float across = abs(through.y - mix(shape.y, shape.z, 0.45));
	float shade = SL_BAR / (SL_BAR + soft * 0.5);
	float lit = 1.0 - shade * (1.0 - smoothstep(SL_BAR * 0.5, SL_BAR * 0.5 + soft, min(off, across)));
	return open.x * open.y * lit;
}

// Light at p (world) on a face with normal n, seen from direction eye. rough: 0..1 of a wet
// surface; gloss 0 = nothing is mirrored.
StreetLight street_light(vec3 p, vec3 n, vec3 eye, float rough, float gloss SL_STONES) {
	StreetLight sum;
	sum.spread = vec3(0.0);
	sum.shine = vec3(0.0);
	ivec2 cell = ivec2(floor((p.xz - street_light_grid.xy) / SL_CELL));
	ivec2 size = ivec2(street_light_grid.zw);
	if (cell.x < 0 || cell.y < 0 || cell.x >= size.x || cell.y >= size.y) {
		return sum;
	}
	vec4 list = sl_texel(cell.y * size.x + cell.x);
	int from = int(list.x);
	int count = int(list.y);
	for (int i = 0; i < count; i++) {
		int k = from + i * SL_TEXELS;
		vec4 place = sl_texel(k);
		vec4 shape = sl_texel(k + 2);
		vec3 off = p - place.xyz;
		if (off.y < -1.5 || off.y > shape.z + 2.5) {
			continue;
		}
		vec4 look = sl_texel(k + 1);
		vec3 face = vec3(look.y, 0.0, look.z);
		vec3 along = vec3(-look.z, 0.0, look.y);
		vec3 to;
		float light;
		float reach;
		if (look.x == SL_LAMP) {
			reach = length(off.xz) / shape.w;
			to = vec3(0.0, shape.y, 0.0) - off;
			// The head shines down: walls fade out towards its height.
			light = (1.0 - 0.45 * reach) * (1.0 - smoothstep(shape.y * 0.4, shape.y, off.y));
			// The material of the house itself adds the lamp above its door (entrance_light).
			light *= shape.y < 3.0 ? smoothstep(0.3, 0.8, n.y) : 1.0;
		} else {
			vec3 at = vec3(dot(off, along), off.y, dot(off, face));
			if (at.z < -0.4) {
				continue;
			}
			float beside = max(abs(at.x) - shape.x, 0.0);
			reach = length(vec2(beside, at.z)) / shape.w;
			vec3 lamp;
			if (look.x == SL_TUBE) {
				lamp = vec3(clamp(at.x, -shape.x, shape.x), shape.y, 0.35);
				// Its mirror image lies where the look back from the ground meets the wall.
				vec3 back = reflect(-eye, n);
				float ahead = dot(back, face);
				if (gloss > 0.0 && ahead < -0.02) {
					float hit = at.x + dot(back, along) * at.z / -ahead;
					lamp.x = mix(lamp.x, clamp(hit, -shape.x, shape.x), 0.7);
				}
				vec3 way = lamp - at;
				light = 5.0 / (2.0 + dot(way, way) * 0.5);
				light *= mix(1.0, SL_SIGN, smoothstep(0.3, 0.8, n.y));
			} else {
				light = sl_window(at, shape, lamp);
				vec3 way = lamp - at;
				light *= 5.0 / (2.0 + dot(way, way) * 0.3);
			}
			// Little goes up past its upper edge, and that ends softly.
			light *= 1.0 - smoothstep(-0.5, 2.3, off.y - shape.z);
			float upright = 1.0 - smoothstep(0.3, 0.8, n.y);
			light *= mix(1.0, mix(SL_OWN_WALL, 1.0, smoothstep(0.6, 3.0, at.z)), upright);
			vec3 way = lamp - at;
			to = along * way.x + vec3(0.0, way.y, 0.0) + face * way.z;
		}
		if (reach >= 1.0) {
			continue;
		}
		float fade = 1.0 - reach * reach;
		to = normalize(to);
		int c = int(place.w);
		vec3 tint = vec3(float(c >> 16), float((c >> 8) & 255), float(c & 255)) / 255.0;
		tint *= tint * (light * fade * fade * look.w);
#ifdef SL_PAVING
		tint *= paving_shade(stones, to);
#endif
		sum.spread += tint * sl_facing(n, to);
		if (gloss > 0.0) {
#ifdef SL_PAVING
			if (paving_relief.y > 0.0) {
				sum.shine += tint * (sl_streak(n, eye, to, rough) * gloss);
				continue;
			}
#endif
			sum.shine += tint * (sl_mirror(n, eye, to, rough) * gloss);
		}
	}
	return sum;
}
