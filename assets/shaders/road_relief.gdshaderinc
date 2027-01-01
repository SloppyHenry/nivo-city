// Relief of the carriageway (RoadRelief): slopes and gloss only, far weaker than on the sidewalk.
// 0 = off.
global uniform float road_relief;

// A dry road shows its grain; on a wet one more of it would break up the mirrored lights.
const float RR_DRY = 0.75;
// Anthracite: this much lighter, and this share of the violet tint is gone.
const float RR_LIGHT = 0.55;
const float RR_GREY = 0.7;
// Tar joints: a wandering line every so many meters across, in pieces this long, some are missing.
const vec2 RR_EVERY = vec2(11.0, 9.0);
const float RR_SHARE = 0.4;
const float RR_HALF = 0.055;
const float RR_PIXELS = 16.0;
const float RR_TO = 32.0;

float rr_slope(float wet, float before) {
	return mix(before, max(before, RR_DRY * (1.0 - 0.6 * wet)), road_relief);
}

vec3 rr_tone(vec3 color) {
	float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
	return mix(color, mix(color, vec3(grey), RR_GREY) * (1.0 + RR_LIGHT), road_relief);
}

// Joint at p (m), seen from dist: x = how much tar lies here, yz = slope of its edges.
vec3 rr_tar(vec2 p, float dist) {
	vec3 sum = vec3(0.0);
	if (road_relief <= 0.0 || dist > RR_TO) {
		return sum;
	}
	p = (floor(p * RR_PIXELS) + 0.5) / RR_PIXELS;
	for (int turn = 0; turn < 2; turn++) {
		vec2 q = turn == 0 ? p : p.yx;
		vec2 cell = floor(q / RR_EVERY);
		float roll = fract(sin(dot(cell, vec2(12.99, 78.23)) + float(turn) * 5.3) * 43758.5453);
		if (roll > RR_SHARE) {
			continue;
		}
		float wander = sin(q.y * 0.8 + roll * 40.0) * 0.3 + sin(q.y * 2.9 + roll * 90.0) * 0.1;
		float off = q.x - (cell.x + 0.5) * RR_EVERY.x - wander;
		float tar = step(abs(off), RR_HALF);
		float slope = sign(off) * 0.35 * step(abs(off), RR_HALF + 0.06) * (1.0 - tar);
		sum += vec3(tar, turn == 0 ? vec2(slope, 0.0) : vec2(0.0, slope));
	}
	return sum * road_relief * (1.0 - smoothstep(RR_TO * 0.5, RR_TO, dist));
}
