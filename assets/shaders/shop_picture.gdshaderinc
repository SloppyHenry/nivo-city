// The room of a shop from afar: a picture of exactly the room that stands in the house, with its
// depth, taken by `tools/dev/innenraum/laden_bild.gd` ([ShopPictures]). The line of sight is
// followed through it, so things shift against each other as they will in the real room.

// x, z, first room, number of rooms per house, found by its place (`fensterbild.rs`).
uniform sampler2D shop_table : filter_nearest, repeat_disable;
// Per room: x0, z0, x1, z1 | floor, ceiling, distance of the camera, its height.
uniform sampler2D shop_boxes : filter_nearest, repeat_disable;
uniform sampler2DArray shop_pictures : filter_linear_mipmap, repeat_disable;
// Brightest light a picture holds.
uniform float shop_picture_peak = 2.0;
const int SHOP_TABLE_EDGE = 128;
const int SHOP_TABLE_TRIES = 12;
// Height of a pixel on the screen at one metre (m), and a picture's width in texels.
const float SHOP_PIXEL = 0.0014;
const float SHOP_TEXELS = 256.0;
const vec2 SHOP_STEPS_NEAR = vec2(12.0, 40.0);

// First room and number of rooms of the house at [at]; number 0 = no pictures.
vec2 shop_house_rooms(vec2 at) {
	uvec2 cell = uvec2(ivec2(floor((at + 0.0137) * 2.0)));
	uint h = (cell.x * 73856093u) ^ (cell.y * 19349663u);
	int from = int((h ^ (h >> 15u)) % uint(SHOP_TABLE_EDGE * SHOP_TABLE_EDGE));
	for (int k = 0; k < SHOP_TABLE_TRIES; k++) {
		int i = (from + k) % (SHOP_TABLE_EDGE * SHOP_TABLE_EDGE);
		vec4 one = texelFetch(shop_table, ivec2(i % SHOP_TABLE_EDGE, i / SHOP_TABLE_EDGE), 0);
		if (one.w > 0.0 && max(abs(one.x - at.x), abs(one.y - at.y)) < 0.05) {
			return one.zw;
		}
	}
	return vec2(0.0);
}

// The room of [rooms] behind a pane at [p] (space of the house), -1 = none.
float shop_room_at(vec2 rooms, vec3 p) {
	float best = -1.0;
	float least = 1.5;
	for (int k = 0; k < int(rooms.y); k++) {
		vec4 box = texelFetch(shop_boxes, ivec2(0, int(rooms.x) + k), 0);
		vec2 beside = max(max(box.xy - p.xz, p.xz - box.zw), vec2(0.0));
		float off = length(beside);
		if (off < least && min(beside.x, beside.y) < 0.2) {
			least = off;
			best = rooms.x + float(k);
		}
	}
	return best;
}

// Light seen from [from] along [ray] (space of the house, any length) in the room [room];
// [away] = distance of the eye.
vec3 shop_picture(float room, vec3 from, vec3 ray, float away) {
	vec4 ground = texelFetch(shop_boxes, ivec2(0, int(room + 0.5)), 0);
	vec4 more = texelFetch(shop_boxes, ivec2(1, int(room + 0.5)), 0);
	vec3 low = vec3(ground.x, more.x, ground.y);
	vec3 high = vec3(ground.z, more.y, ground.w);
	vec3 size = high - low;
	vec3 way = normalize(ray);
	way += vec3(lessThan(abs(way), vec3(1e-4))) * 2e-4;
	vec3 a = (low - from) / way;
	vec3 b = (high - from) / way;
	vec3 first = min(a, b);
	vec3 last = max(a, b);
	float t0 = max(0.0, max(first.x, max(first.y, first.z)));
	float t1 = min(last.x, min(last.y, last.z));
	// Past the room one sees the side of the window opening.
	bool past = t1 <= t0;
	t1 = max(t1, t0 + 0.01);
	vec3 eye = vec3((low.x + high.x) * 0.5, more.w, low.z - more.z);
	float lod = max(0.0, log2(away * SHOP_PIXEL * SHOP_TEXELS / size.x));
	int steps = int(mix(20.0, 5.0, smoothstep(SHOP_STEPS_NEAR.x, SHOP_STEPS_NEAR.y, away)));
	vec4 seen = vec4(0.0);
	float before = 0.0;
	vec2 uv_before = vec2(0.0);
	for (int i = 0; i <= steps; i++) {
		vec3 p = clamp(from + way * mix(t0, t1, float(i) / float(steps)), low, high);
		float deep = p.z - low.z;
		vec2 on = eye.xy + (p.xy - eye.xy) * more.z / (deep + more.z);
		vec2 uv = vec2((on.x - low.x) / size.x, (high.y - on.y) / size.y);
		seen = textureLod(shop_pictures, vec3(uv, room), lod);
		float over = deep / size.z - seen.a;
		if (over >= 0.0) {
			if (i > 0) {
				uv = mix(uv_before, uv, clamp(before / max(before + over, 1e-4), 0.0, 1.0));
				seen = textureLod(shop_pictures, vec3(uv, room), lod);
			}
			break;
		}
		before = -over;
		uv_before = uv;
	}
	return seen.rgb * seen.rgb * shop_picture_peak * (past ? 0.35 : 1.0);
}
