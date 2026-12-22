// Snow from the weather (global `weather`, y = snow cover 0..1).
// Ground: a calm, closed cover. A smooth noise field in world space is cut
// with a soft edge at a threshold that sinks as the cover grows: thin snow
// starts as soft patches that flow together, from about 40 % cover the ground
// is closed. Large, gentle drifts (snow_world_normal) keep it from looking
// painted; wheel and foot tracks (snow_trail) are soft grey-blue ruts.
global uniform vec4 weather;
// Tracks of wheels and feet (SnowTrails): world-anchored map that repeats
// every rect.z m, used within rect.z / 2 of the camera at rect.xy (w = 1: valid).
global uniform sampler2D snow_trail_map : filter_linear, repeat_enable;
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

// Night white: a full white turns every roof and square into the brightest thing
// around, brighter than the windows. Lamps still lift it to white.
const vec3 SNOW_WHITE = vec3(0.52, 0.55, 0.62);
// Packed snow in ruts and footprints: cooler and darker.
const vec3 SNOW_SLUSH = vec3(0.34, 0.38, 0.45);
// Field range of the rounded rim (field units 0..1).
const float SNOW_RIM = 0.16;
// Slope of the rim normal.
const float SNOW_BUMP = 0.5;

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
	// Four bilinear taps half a pixel apart: soft rut edges, no pixel stairs.
	vec2 uv = fract(world_pos.xz / snow_trail_rect.z);
	float px = 0.5 / float(textureSize(snow_trail_map, 0).x);
	float t = textureLod(snow_trail_map, uv + vec2(px, px), 0.0).r
		+ textureLod(snow_trail_map, uv + vec2(-px, px), 0.0).r
		+ textureLod(snow_trail_map, uv + vec2(px, -px), 0.0).r
		+ textureLod(snow_trail_map, uv + vec2(-px, -px), 0.0).r;
	return smoothstep(0.0, 0.8, t * 0.25);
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
	return 1.0 - ws_cover() * 2.6;
}

// Rounded height of the snow (0 at the rim, 1 on the body) plus gentle
// undulation of the closed cover, so it is no flat paint.
float ws_height(vec2 xz) {
	float t = ws_threshold();
	float body = smoothstep(t, t + SNOW_RIM, ws_field(xz));
	return body * (0.8 + 0.2 * ws_noise(xz * 0.22 + 5.0));
}

// 0..1 snow on this fragment (soft, anti-aliased rim).
float snow_amount(vec3 world_pos, vec3 world_normal) {
	float up = smoothstep(0.55, 0.8, world_normal.y);
	if (up <= 0.0 || weather.y <= 0.001) {
		return 0.0;
	}
	float t = ws_threshold();
	float s = smoothstep(t - 0.05, t + 0.07, ws_field(world_pos.xz)) * up;
	return s * (1.0 - snow_trail(world_pos) * 0.3) * snow_open(world_pos);
}

// Dark contact band on the bare ground right next to a patch (shadow of the
// snow lip). 0..1.
float snow_contact(vec3 world_pos, vec3 world_normal) {
	if (weather.y <= 0.001 || world_normal.y < 0.55) {
		return 0.0;
	}
	// Kept soft and faint: a hard dark ring made the patches look dirty.
	float t = ws_threshold();
	float f = ws_field(world_pos.xz);
	return smoothstep(t - 0.12, t, f) * (1.0 - smoothstep(t, t + 0.05, f)) * 0.3;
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

// Thin snow at the soft rim is a touch greyer, the body white; ruts and
// footprints turn into cool grey-blue packed snow.
vec3 snow_color(vec3 world_pos) {
	vec3 c = SNOW_WHITE * mix(0.88, 1.0, ws_height(world_pos.xz));
	return mix(c, SNOW_SLUSH, snow_trail(world_pos) * 0.75);
}

// Snow throws back the night sky and city glow: a little own light keeps
// caps on crowns and roofs readable where no lamp shines from above.
const float SNOW_FILL = 0.05;

vec3 snow_on(vec3 albedo, vec3 world_pos, vec3 world_normal) {
	return mix(albedo, snow_color(world_pos), snow_amount(world_pos, world_normal));
}

// Flat normal of the face under the fragment (world space).
vec3 snow_face_normal(vec3 world_pos) {
	return normalize(cross(dFdx(world_pos), dFdy(world_pos)));
}
