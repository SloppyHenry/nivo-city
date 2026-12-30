// The room of a shop as seen through its panes: found along the line of sight, so it shifts like
// a real one. Metres. `SHOP_WARES`: goods behind the pane,
// a counter and a wall of shelves; `SHOP_GUESTS`: tables under
// low lamps and a bar with bottles on the wall behind.

uniform vec3 shop_warm : source_color;
uniform vec3 shop_wood : source_color;
const float SHOP_STEP = 0.3;
const float SHOP_COUNTER = 1.3;
const float SHOP_DEEP = 3.2;
const float SHOP_FLOOR = 0.25;
const float SHOP_CEILING = 2.95;
const float SHOP_SHELF = 0.5;
const vec3 SHOP_PANEL = vec3(0.17, 0.105, 0.062);
const vec2 SHOP_FADE = vec2(24.0, 48.0);
const float SHOP_WARES = 0.0;
const float SHOP_GUESTS = 1.0;
const vec2 BAR_SHELVES = vec2(1.35, 2.35);

float shop_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ceiling at [deep] metres behind the pane: round lamps.
vec3 shop_ceiling(float x, float deep) {
	vec2 lamp = fract(vec2(x, deep) / vec2(1.6, 1.1)) - 0.5;
	return shop_warm * mix(0.22, 1.0, 1.0 - smoothstep(0.1, 0.16, length(lamp)));
}

// Wall of shelves with goods.
vec3 shop_shelves(vec2 wall) {
	float row = (wall.y - SHOP_FLOOR) / SHOP_SHELF;
	vec2 place = vec2(floor(wall.x / 0.17), floor(row));
	float pick = shop_hash(place);
	float up = fract(row);
	float gap = step(0.12, fract(wall.x / 0.17));
	float ware = gap * step(0.12, up) * step(up, 0.35 + 0.45 * pick) * step(0.15, fract(pick * 7.0));
	vec3 seen = shop_warm * 0.14;
	seen = mix(seen, shop_warm * mix(vec3(0.45, 0.22, 0.1), vec3(0.4), fract(pick * 13.0)), ware);
	return mix(shop_wood * 2.5, seen, step(0.12, up));
}

// Wall behind the bar: panels below, two lit shelves of bottles, plaster above.
vec3 shop_bar(vec2 wall) {
	if (wall.y < BAR_SHELVES.x) {
		return shop_warm * SHOP_PANEL * (0.6 + 0.4 * step(0.06, fract(wall.x / 0.6)));
	}
	if (wall.y > BAR_SHELVES.y) {
		return shop_warm * 0.2;
	}
	float up = fract((wall.y - BAR_SHELVES.x) / 0.5);
	float slot = floor(wall.x / 0.12);
	float pick = shop_hash(vec2(slot, floor((wall.y - BAR_SHELVES.x) / 0.5)));
	float across = abs(fract(wall.x / 0.12) - 0.5);
	float bottle = step(across, up < 0.5 ? 0.34 : 0.14) * step(0.1, up) * step(up, 0.55 + 0.25 * pick);
	vec3 glass = shop_warm * mix(vec3(0.5, 0.24, 0.08), vec3(0.24, 0.32, 0.16), step(0.6, pick));
	vec3 seen = mix(shop_warm * 0.42, glass, bottle);
	return mix(shop_wood * 2.5, seen, step(0.08, up));
}

// What stands in front of the wall, seen at [near]; a negative red channel = nothing.
vec3 shop_front(vec2 near, float kind) {
	if (kind < 0.5) {
		if (near.y < 1.15 && fract(near.x / 6.0) < 0.5) {
			vec3 panel = SHOP_PANEL * (0.8 + 0.4 * step(0.08, fract(near.x / 0.5)));
			return shop_warm * mix(panel, vec3(0.5), step(1.08, near.y));
		}
		return vec3(-1.0);
	}
	float across = abs(fract(near.x / 1.7) - 0.5) * 1.7;
	float cable = step(across, 0.012) * step(1.95, near.y);
	float shade = step(across, 0.2 - (near.y - 1.72) * 0.5) * step(1.72, near.y) * step(near.y, 1.95);
	if (shade > 0.5) {
		return shop_warm * 0.95;
	}
	float table = step(across, 0.38) * step(0.94, near.y) * step(near.y, 1.0);
	float leg = step(across, 0.04) * step(near.y, 0.94);
	float chair = step(abs(across - 0.56), 0.035) * step(near.y, 1.15);
	float seat = step(abs(across - 0.48), 0.11) * step(0.68, near.y) * step(near.y, 0.73);
	if (table > 0.5) {
		return shop_warm * 0.45;
	}
	return max(max(leg, chair), max(seat, cable)) > 0.5 ? shop_wood * 1.2 : vec3(-1.0);
}

// Goods laid out right behind the pane on a low step; a negative red channel = nothing.
vec3 shop_display(vec2 at) {
	const float edge = 0.62;
	if (at.y < edge) {
		return shop_warm * SHOP_PANEL * 1.5;
	}
	float slot = floor(at.x / 0.34);
	float pick = shop_hash(vec2(slot, 5.0));
	float across = abs(fract(at.x / 0.34) - 0.5);
	float high = edge + 0.1 + 0.26 * fract(pick * 9.0);
	if (pick < 0.3 || across > 0.2 + 0.2 * fract(pick * 5.0) || at.y > high) {
		return vec3(-1.0);
	}
	vec3 ware = mix(vec3(0.75, 0.32, 0.12), vec3(0.3, 0.42, 0.34), step(0.6, pick));
	return shop_warm * mix(ware, vec3(0.8), step(0.85, pick)) * (at.y > high - 0.03 ? 1.2 : 0.85);
}

// Light from the room behind the pane at [at] (x along the wall, y up); [slope] = way per metre in.
vec3 shop_room(vec2 at, vec2 slope, float away, float kind) {
	vec3 mean = shop_warm * 0.27;
	float blur = smoothstep(SHOP_FADE.x, SHOP_FADE.y, away);
	if (blur >= 1.0) {
		return mean;
	}
	vec2 wall = at + slope * SHOP_DEEP;
	vec3 seen = kind < 0.5 ? shop_display(at + slope * SHOP_STEP) : vec3(-1.0);
	if (seen.r < 0.0) {
		seen = shop_front(at + slope * SHOP_COUNTER, kind);
	}
	if (seen.r >= 0.0) {
		return mix(seen, mean, blur);
	}
	if (wall.y > SHOP_CEILING) {
		float deep = (SHOP_CEILING - at.y) / max(slope.y, 0.001);
		seen = shop_ceiling(at.x + slope.x * deep, deep);
	} else if (wall.y < SHOP_FLOOR) {
		seen = shop_wood * 2.2;
	} else {
		seen = kind < 0.5 ? shop_shelves(wall) : shop_bar(wall);
	}
	return mix(seen, mean, blur);
}
