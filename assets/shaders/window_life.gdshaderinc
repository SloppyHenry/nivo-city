// Life behind the windows: a few windows switch on and off over minutes,
// a few flicker bluish like a television. Cells of about one room
// (world space), so a window never splits into patches.
// light = window emission, cell = room cell (floor of the world position / size).

const vec3 WL_TV = vec3(0.45, 0.62, 1.0);
const float WL_SWITCH_SHARE = 0.05;
const float WL_TV_SHARE = 0.035;

float wl_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

vec3 wl_room(vec3 world_pos) {
	return floor(world_pos / vec3(2.5, 3.0, 2.5));
}

vec3 window_life(vec3 light, vec3 room, float time) {
	float pick = wl_hash(room);
	if (pick < WL_SWITCH_SHARE) {
		// Period 60..180 s, on for 70 % of it; the phase differs per room.
		float period = 60.0 + 120.0 * wl_hash(room + 3.1);
		float phase = fract(time / period + wl_hash(room + 9.7));
		return light * step(phase, 0.7);
	}
	if (pick < WL_SWITCH_SHARE + WL_TV_SHARE) {
		float t = floor(time * 6.0);
		float cut = 0.55 + 0.45 * wl_hash(room + t);
		float peak = max(light.r, max(light.g, light.b));
		return WL_TV * peak * cut;
	}
	return light;
}

