// Snow from the weather (global `weather`, y = snow cover 0..1).
// Ground: the snow lies in soft, rounded drifts. A smooth noise field in world
// space is cut at a threshold that sinks as the cover grows, so the patches
// grow together until the ground is closed (from about 55 % cover). Each patch
// has a rounded height profile; snow_world_normal() bends the normal along it,
// so the rims catch light and shadow and the snow reads as lying on top.
// Foliage: snow_foliage() puts caps on the upper crown only.
global uniform vec4 weather;
// Tracks of wheels and feet (SnowTrails): world-anchored map that repeats
// every rect.z m, used within rect.z / 2 of the camera at rect.xy (w = 1: valid).
global uniform sampler2D snow_trail_map : filter_nearest, repeat_enable;
global uniform vec4 snow_trail_rect;
// Height of the topmost surface from above (SnowShelter): map of rect.z m from
// (rect.x, rect.y); red = distance below the camera at height rect.w / 600 m.
global uniform sampler2D snow_shelter_map : filter_nearest;
global uniform vec4 snow_shelter_rect;
// Something this far above a spot shelters it from snow (cars and people are lower).
const float SNOW_SHELTER_M = 2.2;

// 1 where snow can fall on this spot, 0 under crowns, bridges and canopies.
float snow_open(vec3 world_pos) {
	if (snow_shelter_rect.w == 0.0) {
		return 1.0;
	}
	vec2 uv = (world_pos.xz - snow_shelter_rect.xy) / snow_shelter_rect.z;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 1.0;
	}
	float top = snow_shelter_rect.w - textureLod(snow_shelter_map, uv, 0.0).r * 600.0;
	return step(top, world_pos.y + SNOW_SHELTER_M);
}

const vec3 SNOW_WHITE = vec3(0.8, 0.83, 0.9);
// Field range of the rounded rim (field units 0..1).
const float SNOW_RIM = 0.16;
// Slope of the rim normal.
const float SNOW_BUMP = 1.4;

float ws_hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

// 0..1 how hard the snow is packed by wheels and feet here.
float snow_trail(vec3 world_pos) {
	if (snow_trail_rect.w <= 0.0) {
		return 0.0;
	}
	vec2 d = abs(world_pos.xz - snow_trail_rect.xy);
	if (max(d.x, d.y) > snow_trail_rect.z * 0.45) {
		return 0.0;
	}
	return textureLod(snow_trail_map, fract(world_pos.xz / snow_trail_rect.z), 0.0).r;
}

// Smooth value noise 0..1.
float ws_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = ws_hash(i);
	float b = ws_hash(i + vec2(1.0, 0.0));
	float c = ws_hash(i + vec2(0.0, 1.0));
	float d = ws_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float ws_cover() {
	return clamp(weather.y, 0.0, 1.0);
}

// Drift field: large drifts plus smaller rounded clumps.
float ws_field(vec2 xz) {
	return ws_noise(xz * 0.35) * 0.6 + ws_noise(xz * 1.6 + 17.0) * 0.4;
}

float ws_threshold() {
	return 1.0 - ws_cover() * 1.8;
}

// Rounded height of the snow (0 at the rim, 1 on the body) plus gentle
// undulation of the closed cover, so it is no flat paint.
float ws_height(vec2 xz) {
	float t = ws_threshold();
	float body = smoothstep(t, t + SNOW_RIM, ws_field(xz));
	return body * (0.85 + 0.15 * ws_noise(xz * 0.9 + 5.0));
}

// 0..1 snow on this fragment (soft, anti-aliased rim).
float snow_amount(vec3 world_pos, vec3 world_normal) {
	float up = smoothstep(0.55, 0.8, world_normal.y);
	if (up <= 0.0 || weather.y <= 0.001) {
		return 0.0;
	}
	// Same 0.25 m voxel grid as the snow columns near the camera (SnowVoxels),
	// so the far snow has the same blocky borders.
	float t = ws_threshold();
	float f = ws_field((floor(world_pos.xz * 4.0) + 0.5) * 0.25);
	float s = step(t, f) * up;
	return s * (1.0 - snow_trail(world_pos) * 0.35) * snow_open(world_pos);
}

// Dark contact band on the bare ground right next to a patch (shadow of the
// snow lip). 0..1.
float snow_contact(vec3 world_pos, vec3 world_normal) {
	if (weather.y <= 0.001 || world_normal.y < 0.55) {
		return 0.0;
	}
	float t = ws_threshold();
	float f = ws_field(world_pos.xz);
	return smoothstep(t - 0.05, t, f) * (1.0 - step(t, f));
}

// World-space normal of the snow surface.
vec3 snow_world_normal(vec3 world_pos, vec3 world_normal) {
	const float WS_STEP = 0.06;
	vec2 p = world_pos.xz;
	float h = ws_height(p);
	float gx = (ws_height(p + vec2(WS_STEP, 0.0)) - h) / WS_STEP;
	float gz = (ws_height(p + vec2(0.0, WS_STEP)) - h) / WS_STEP;
	vec3 n = normalize(vec3(-gx * SNOW_BUMP * 0.1, 1.0, -gz * SNOW_BUMP * 0.1));
	return normalize(mix(world_normal, n, 0.85));
}

// The thin rim is greyer (packed, thin snow), the rounded body white; ruts
// and footprints are grey, slushy and let the ground show through.
vec3 snow_color(vec3 world_pos) {
	vec3 c = SNOW_WHITE * mix(0.74, 1.0, ws_height(world_pos.xz));
	return c * mix(1.0, 0.5, snow_trail(world_pos));
}

// Snow throws back the night sky and city glow: a little own light keeps
// caps on crowns and roofs readable where no lamp shines from above.
const float SNOW_FILL = 0.14;

vec3 snow_on(vec3 albedo, vec3 world_pos, vec3 world_normal) {
	return mix(albedo, snow_color(world_pos), snow_amount(world_pos, world_normal));
}

// Flat normal of the face under the fragment (world space).
vec3 snow_face_normal(vec3 world_pos) {
	return normalize(cross(dFdx(world_pos), dFdy(world_pos)));
}

// Snow on foliage (tree crowns, bushes): it lies only where it can rest.
// Upward faces collect it in clumps, the upper crown first ([height] 0 = foot
// .. 1 = top, 1.0 when unknown). Side faces only get the overhanging lip of
// the cap; faces pointing down stay green. Returns 0..1. [voxel] sets the clump size.
float snow_foliage(vec3 world_pos, vec3 world_normal, float height, float voxel) {
	float cover = ws_cover();
	if (cover <= 0.001) {
		return 0.0;
	}
	// Blocky caps in cells of 2.5 voxels: a cell is snowy or not (voxel look),
	// with a coarse pattern so neighbouring cells clump together.
	float size = voxel * 2.5;
	vec3 cell = floor(world_pos / size + 0.001);
	float clump = ws_hash(cell.xz + vec2(cell.y * 7.13)) * 0.45
		+ ws_hash(floor(cell.xz / 3.0) + vec2(floor(cell.y / 3.0) * 3.7)) * 0.55;
	// Lower in the crown the leaves above shelter it.
	float reach = cover * mix(0.6, 1.15, clamp(height, 0.0, 1.0));
	float rest = step(1.0 - reach, clump);
	float up = smoothstep(0.5, 0.8, world_normal.y);
	// Side faces: the snow cap hangs over the upper part of the block, so the
	// crown shows white over green layers from street level too.
	float side = 1.0 - smoothstep(0.2, 0.5, abs(world_normal.y));
	float depth = mix(0.25, 0.6, cover) * (0.6 + 0.8 * ws_hash(cell.xz * 1.7 + vec2(cell.y)));
	float cap = step(1.0 - depth, fract(world_pos.y / size + 0.001));
	return rest * max(up, side * cap);
}
