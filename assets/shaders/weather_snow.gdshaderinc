// Snow from the weather (global `weather`, y = snow cover 0..1).
// Ground: a calm, closed cover. A smooth noise field in world space is cut
// with a soft edge at a threshold that sinks as the cover grows: thin snow
// starts as soft patches that flow together, from about 40 % cover the ground
// is closed. Large, gentle drifts (snow_world_normal) keep it from looking
// painted. Ground shaders take snow_ground: there wheels and feet press ruts into
// the snow, grey-blue at first, down to the bare ground where many drive.
global uniform vec4 weather;
// Ruts of wheels and feet (SnowTrails): world-anchored map that repeats every rect.z m, used
// around the camera at rect.xy. Red = snow pushed away, green = lane ruts of the everyday
// traffic, of which the share rect.w is open right now (0 = no map).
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
	return s * snow_open(world_pos);
}

// Thin snow at the soft rim is a touch greyer, the body white.
vec3 snow_color(vec3 world_pos) {
	return SNOW_WHITE * mix(0.88, 1.0, ws_height(world_pos.xz));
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

// ---- Ground with ruts -------------------------------------------------------

// Depth of a rut (m) for its slopes.
const float SNOW_RUT_DEPTH = 0.09;
// Distance over which ruts fade out towards the end of the map (m).
const vec2 SNOW_RUT_FADE = vec2(75.0, 108.0);

struct SnowGround {
	// 0..1 snow on this fragment and dark contact band next to it.
	float amount;
	float contact;
	vec3 color;
	// World space.
	vec3 normal;
};

// Snow pushed away at a place of the map, 0..1.
float ws_rut_at(vec2 uv) {
	vec2 t = textureLod(snow_trail_map, uv, 0.0).rg;
	return 1.0 - (1.0 - t.r) * (1.0 - t.g * snow_trail_rect.w);
}

// x = snow pushed away 0..1, yz = its slope per m.
vec3 ws_rut(vec2 xz) {
	vec2 d = abs(xz - snow_trail_rect.xy);
	float fade = 1.0 - smoothstep(SNOW_RUT_FADE.x, SNOW_RUT_FADE.y, max(d.x, d.y));
	if (snow_trail_rect.w <= 0.0 || fade <= 0.0) {
		return vec3(0.0);
	}
	vec2 uv = xz / snow_trail_rect.z;
	float px = 1.0 / float(textureSize(snow_trail_map, 0).x);
	float l = ws_rut_at(uv - vec2(px, 0.0));
	float r = ws_rut_at(uv + vec2(px, 0.0));
	float u = ws_rut_at(uv - vec2(0.0, px));
	float o = ws_rut_at(uv + vec2(0.0, px));
	float m = ws_rut_at(uv);
	float metre = snow_trail_rect.z * px * 2.0;
	return vec3((l + r + u + o + m * 2.0) / 6.0, (r - l) / metre, (o - u) / metre) * fade;
}

// How far snow drifts in under a roof: share of the roof's height, limits in m. A ledge high
// up a facade shelters nothing, a canopy only its inner part, a bridge its middle.
const float SNOW_DRIFT = 0.4;
const vec2 SNOW_DRIFT_M = vec2(1.0, 6.0);

// Share of the four nearest cells of the roof map that are open at height y, blended.
float ws_open_at(vec2 xz, float y, float size) {
	vec2 at = (xz - snow_shelter_rect.xy) / snow_shelter_rect.z * size;
	vec4 deep = textureGather(snow_shelter_map, at / size, 0);
	vec4 open = step(vec4(snow_shelter_rect.w - y - SNOW_SHELTER_M), deep * 600.0);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(at - 0.5));
	return mix(mix(open.w, open.z, f.x), mix(open.x, open.y, f.x), f.y);
}

// Snow cover of the ground under roofs, 0..1: closed in the open right up to the edge of a
// roof, from there it thins out softly over the drift distance.
float snow_open_soft(vec3 world_pos) {
	if (snow_shelter_rect.w == 0.0) {
		return 1.0;
	}
	vec2 xz = world_pos.xz;
	float size = float(textureSize(snow_shelter_map, 0).x);
	vec2 edge = min(xz - snow_shelter_rect.xy, snow_shelter_rect.xy + snow_shelter_rect.z - xz);
	float margin = min(edge.x, edge.y);
	if (margin < SNOW_DRIFT_M.y + 1.0) {
		return 1.0;
	}
	if (ws_open_at(xz, world_pos.y, size) > 0.999) {
		return 1.0;
	}
	float deep = textureLod(snow_shelter_map, (xz - snow_shelter_rect.xy) / snow_shelter_rect.z, 0.0).r;
	float above = snow_shelter_rect.w - deep * 600.0 - world_pos.y;
	float reach = clamp(above * SNOW_DRIFT, SNOW_DRIFT_M.x, SNOW_DRIFT_M.y);
	reach *= 0.8 + 0.4 * ws_noise(xz * 0.9 + 31.0);
	// Two rings of the golden angle: how much sky-open ground lies around.
	float open = 0.0;
	for (int i = 0; i < 10; i++) {
		float a = float(i) * 2.39996;
		float r = reach * sqrt((float(i) + 0.5) / 10.0);
		open += ws_open_at(xz + vec2(cos(a), sin(a)) * r, world_pos.y, size);
	}
	return smoothstep(0.02, 0.38, open / 10.0);
}

SnowGround snow_ground(vec3 world_pos, vec3 world_normal) {
	SnowGround g;
	g.amount = 0.0;
	g.contact = 0.0;
	g.color = SNOW_WHITE;
	g.normal = world_normal;
	float up = smoothstep(0.55, 0.8, world_normal.y);
	if (up <= 0.0 || weather.y <= 0.001) {
		return g;
	}
	vec2 xz = world_pos.xz;
	float t = ws_threshold();
	float field = ws_field(xz);
	// Dark band on the bare ground right next to a patch. Kept soft and faint: a hard dark
	// ring made the patches look dirty.
	g.contact = smoothstep(t - 0.12, t, field) * (1.0 - smoothstep(t, t + 0.05, field)) * 0.3;
	g.amount = smoothstep(t - 0.05, t + 0.07, field) * up;
	if (g.amount <= 0.0) {
		return g;
	}
	g.amount *= snow_open_soft(world_pos);
	vec3 rut = ws_rut(xz);
	float height = ws_height(xz);
	g.color = SNOW_WHITE * mix(0.88, 1.0, height);
	if (rut.x > 0.0) {
		// Thin snow is worn through sooner; clumps stay a little longer.
		float worn = rut.x * mix(1.5, 1.0, ws_cover()) + (ws_noise(xz * 5.0) - 0.5) * 0.16;
		g.amount *= 1.0 - smoothstep(0.5, 0.92, worn) * 0.96;
		g.color = mix(g.color, SNOW_SLUSH, smoothstep(0.02, 0.42, rut.x) * 0.9);
	}
	const float WS_STEP = 0.06;
	float gx = (ws_height(xz + vec2(WS_STEP, 0.0)) - height) / WS_STEP;
	float gz = (ws_height(xz + vec2(0.0, WS_STEP)) - height) / WS_STEP;
	vec2 slope = vec2(gx, gz) * SNOW_BUMP * 0.1 - rut.yz * SNOW_RUT_DEPTH;
	g.normal = normalize(mix(world_normal, normalize(vec3(-slope.x, 1.0, -slope.y)), 0.85));
	return g;
}
