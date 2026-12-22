// Light under water: small ripples of the surface seen from below, the wandering light pattern
// (caustics) they throw on the ground, and soft light shafts. Own code, no shared include.

float uw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float ripple_height(vec2 xz, float t) {
	return uw_noise(xz * 1.7 + vec2(t * 0.4, t * 0.25)) + 0.5 * uw_noise(xz * 3.9 - t * 0.6);
}

vec2 ripple_slope(vec2 xz, float t) {
	float e = 0.15;
	float h = ripple_height(xz, t);
	return vec2(ripple_height(xz + vec2(e, 0.0), t) - h, ripple_height(xz + vec2(0.0, e), t) - h)
		/ e * 0.08;
}

// Cell pattern: bright thin lines where cells meet, slowly wandering.
float caustic_layer(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = fract(sin(vec2(dot(i + g, vec2(127.1, 311.7)), dot(i + g, vec2(269.5, 183.3))))
				* 43758.5453);
			vec2 o = g + 0.5 + 0.4 * sin(t * 0.6 + 6.2831 * h) - f;
			float dd = dot(o, o);
			if (dd < d1) {
				d2 = d1;
				d1 = dd;
			} else if (dd < d2) {
				d2 = dd;
			}
		}
	}
	return 1.0 - smoothstep(0.0, 0.12, sqrt(d2) - sqrt(d1));
}

float caustics(vec2 xz, float t, float full) {
	float c = caustic_layer(xz * 0.9, t);
	if (full > 0.5) {
		c = c * 0.6 + 0.4 * caustic_layer(xz * 1.6 + 3.1, t * 1.3);
	}
	return c;
}

// Soft shafts: brightness of the light falling down, sampled along the view ray.
float shafts(vec3 cam, vec3 dir, float t, float len) {
	if (len < 0.5) {
		return 0.0;
	}
	float sum = 0.0;
	for (int k = 0; k < 6; k++) {
		vec3 q = cam + dir * len * (float(k) + 0.5) / 6.0;
		vec2 shift = q.xz - vec2(0.3, 0.15) * q.y;
		sum += smoothstep(0.55, 0.9, uw_noise(shift * 0.35 + t * 0.05));
	}
	return sum / 6.0 * clamp(len / 10.0, 0.0, 1.0);
}
