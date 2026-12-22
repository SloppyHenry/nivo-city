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

// One layer of the light net: soft bright lines where cells meet, brighter knots, uneven.
float caustic_layer(vec2 p, vec2 drift) {
	p += drift;
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = fract(sin(vec2(dot(i + g, vec2(127.1, 311.7)), dot(i + g, vec2(269.5, 183.3))))
				* 43758.5453);
			vec2 o = g + 0.5 + 0.35 * sin(drift.yx * 1.7 + 6.2831 * h) - f;
			float dd = dot(o, o);
			if (dd < d1) {
				d2 = d1;
				d1 = dd;
			} else if (dd < d2) {
				d2 = dd;
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	return exp(-edge * 9.0) * (0.6 + 0.4 * uw_noise(p * 0.7));
}

// Two layers drifting against each other (mesh about 0.6 m); where both are bright, knots glow.
float caustics(vec2 xz, float t, float full) {
	vec2 p = xz * 1.7;
	float a = caustic_layer(p, vec2(t * 0.21, t * 0.13));
	if (full < 0.5) {
		return a * a * 0.9;
	}
	float b = caustic_layer(p * 1.13 + 7.3, vec2(-t * 0.17, t * 0.19));
	return a * b * 1.8 + (a + b) * 0.08;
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
