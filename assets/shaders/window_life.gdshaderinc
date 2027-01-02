// Life behind the windows: a few windows switch on and off over minutes, in flats a few
// shimmer softly from a television. Cells are the rooms of the house (WindowCells): a storey and
// the panes between two gaps in the wall, so a window never splits into patches.
// light = window emission, room = cell in the house + its place (wl_room), tv = it is a flat.

const vec3 WL_TV = vec3(0.62, 0.72, 1.0);
const float WL_SWITCH_SHARE = 0.05;
const float WL_TV_SHARE = 0.035;
// How far the light turns from the lamp to the screen, and how deep it dips between two scenes.
const float WL_TV_MIX = 0.55;
const float WL_TV_DIP = 0.3;
const float WL_TV_RATE = 1.4;
const float WL_STOREY = 3.0;

float wl_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// Room number `cell` (from 1) on the side `face` of the house whose origin is at `place`.
vec3 wl_room(float cell, float face, float height, vec3 place) {
	vec2 seat = fract(floor(place.xz * 4.0) * vec2(0.137, 0.271)) * 61.0;
	return vec3(cell + 64.0 * face + floor(seat.x), floor(height / WL_STOREY), floor(seat.y));
}

vec3 window_life(vec3 light, vec3 room, bool tv, float time) {
	float pick = wl_hash(room);
	if (pick < WL_SWITCH_SHARE) {
		// Period 60..180 s, on for 70 % of it; the phase differs per room.
		float period = 60.0 + 120.0 * wl_hash(room + 3.1);
		float phase = fract(time / period + wl_hash(room + 9.7));
		return light * step(phase, 0.7);
	}
	if (tv && pick < WL_SWITCH_SHARE + WL_TV_SHARE) {
		float t = time * WL_TV_RATE + 37.0 * wl_hash(room + 5.3);
		float scene = floor(t);
		float shine = mix(wl_hash(room + mod(scene, 512.0)), wl_hash(room + mod(scene + 1.0, 512.0)),
				smoothstep(0.0, 1.0, fract(t)));
		float peak = max(light.r, max(light.g, light.b));
		return mix(light, WL_TV * peak, WL_TV_MIX) * (1.0 - WL_TV_DIP * shine);
	}
	return light;
}
