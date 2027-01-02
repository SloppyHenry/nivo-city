// Look of the houses at night, the same in the near and the far stage (building_merged,
// building_far): windows in deep lamp colors, walls in their own dark color, dark feet.
// Needs window_life.gdshaderinc. 0 = off (houses with a look of their own, CityLook).
uniform float city_look = 1.0;

const vec3 CK_LUMA = vec3(0.2126, 0.7152, 0.0722);
// Lamp colors (linear): every house has a main one, some rooms take another.
const vec3 CK_AMBER = vec3(1.0, 0.54, 0.13);
const vec3 CK_HONEY = vec3(1.0, 0.67, 0.23);
const vec3 CK_ORANGE = vec3(1.0, 0.43, 0.10);
const vec3 CK_GREEN = vec3(0.42, 0.72, 0.36);
const vec3 CK_ROSE = vec3(0.88, 0.42, 0.46);
// Walls without a color of their own: brick, dark brown, slate (relative to their brightness).
const vec3 CK_BRICK = vec3(1.42, 0.90, 0.66);
const vec3 CK_BROWN = vec3(1.22, 0.96, 0.76);
const vec3 CK_SLATE = vec3(0.9, 1.03, 1.06);
const float CK_WALL = 0.5;
// Few rooms are dark; the others differ in brightness.
const float CK_DARK_SHARE = 0.08;
const float CK_DARK = 0.05;
const float CK_WARM = 0.89;
const float CK_DIM = 0.66;
// Lamps of the street light the walls up to here (m).
const vec2 CK_STREET = vec2(2.5, 8.0);

// `light` in the color `tone`, never brighter than before.
vec3 ck_tint(vec3 light, vec3 tone) {
	float peak = max(light.r, max(light.g, light.b));
	return tone * min(dot(light, CK_LUMA) / dot(tone, CK_LUMA), peak * 1.2);
}

// The main lamp color of the house at `seat` (x, z).
vec3 ck_main(vec2 seat) {
	float house = wl_hash(vec3(seat, 13.0));
	return house < 0.4 ? CK_AMBER : (house < 0.78 ? CK_HONEY : CK_ORANGE);
}

// Light of a pane of `room` in the house at `seat`. Colors other than warm ones come with a
// number above CK_WARM; `most` caps it.
vec3 ck_pane(vec3 light, vec3 room, vec2 seat, float most) {
	float pick = min(wl_hash(room + 8.1), most);
	vec3 tone = ck_main(seat);
	tone = pick > 0.60 ? CK_AMBER : tone;
	tone = pick > 0.74 ? CK_HONEY : tone;
	tone = pick > 0.88 ? CK_ORANGE : tone;
	tone = pick > 0.90 ? CK_GREEN : tone;
	tone = pick > 0.97 ? CK_ROSE : tone;
	float level = mix(CK_DIM, 1.0, wl_hash(room + 1.9));
	level *= wl_hash(room + 5.3) < CK_DARK_SHARE ? CK_DARK : 1.0;
	return mix(light, ck_tint(light, tone) * level, city_look);
}

vec3 ck_window(vec3 light, vec3 room, vec2 seat) {
	return ck_pane(light, room, seat, 1.0);
}

// A pane below the lowest storey with rooms (shops, halls): always lit, in the house's color.
vec3 ck_below(vec3 light, vec2 seat) {
	return mix(light, ck_tint(light, ck_main(seat)), city_look);
}

// A pane that belongs to no room: one warm color per storey.
vec3 ck_storey(vec3 light, float height, vec2 seat) {
	return ck_pane(light, vec3(0.0, floor(height / WL_STOREY), 0.0), seat, CK_WARM);
}

// Painted or colored walls keep their color, the others take one house by house.
vec3 ck_wall(vec3 wall, vec2 seat) {
	float luma = dot(wall, CK_LUMA);
	float top = max(wall.r, max(wall.g, wall.b));
	float sat = (top - min(wall.r, min(wall.g, wall.b))) / max(top, 0.001);
	float pick = wl_hash(vec3(seat, 11.0));
	vec3 tone = pick < 0.24 ? CK_BRICK : (pick > 0.60 ? CK_SLATE : CK_BROWN);
	vec3 own = max(vec3(luma) + (wall - luma) * 1.3, vec3(0.0));
	return mix(wall, mix(tone * luma, own, smoothstep(0.35, 0.65, sat)), city_look);
}

// Everything that is not glass is darker; feet of the houses and undersides of cornices most.
float ck_shade(float height, float down) {
	float foot = mix(0.45, 1.0, smoothstep(0.0, 1.1, height));
	foot *= mix(0.85, 1.0, smoothstep(0.0, 3.2, height));
	return foot * mix(1.0, 0.5, smoothstep(0.4, 0.9, -down)) * mix(1.0, CK_WALL, city_look);
}

// Share of the street's light at this height of a wall.
float ck_street(float height) {
	return mix(1.0, 1.0 - smoothstep(CK_STREET.x, CK_STREET.y, height), city_look);
}
