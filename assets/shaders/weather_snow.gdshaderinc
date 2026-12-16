// Snow cover from the weather (global `weather`, y = snow cover 0..1) on faces
// that point up: voxel cells of 0.25 m fill one by one as the cover grows, so
// the snow reads as a pixel layer, thick where it drifts first.
global uniform vec4 weather;

const vec3 SNOW_WHITE = vec3(0.6, 0.6, 0.62);
const float SNOW_VOXEL = 4.0;

float ws_hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

// 0..1 snow on this fragment.
float snow_amount(vec3 world_pos, vec3 world_normal) {
	float up = smoothstep(0.55, 0.8, world_normal.y);
	if (up <= 0.0 || weather.y <= 0.001) {
		return 0.0;
	}
	vec2 cell = floor(world_pos.xz * SNOW_VOXEL);
	// Coarse drift pattern plus per-voxel noise.
	float drift = ws_hash(floor(cell / 6.0)) * 0.35;
	float fill = step(ws_hash(cell) * 0.65 + drift, weather.y * 1.1);
	return fill * up;
}

vec3 snow_on(vec3 albedo, vec3 world_pos, vec3 world_normal) {
	return mix(albedo, SNOW_WHITE, snow_amount(world_pos, world_normal));
}
