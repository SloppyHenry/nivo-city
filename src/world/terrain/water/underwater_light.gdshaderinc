// Light under water: small ripples of the surface seen from below, the wandering light pattern
// (caustics) they throw on the ground, and soft light shafts. Own code, no shared include.

// Integer hash (pcg2d): exact also far from the origin, where sin-based hashes break into blocks.
uvec2 uw_pcg(uvec2 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v = v ^ (v >> 16u);
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v = v ^ (v >> 16u);
	return v;
}

vec2 uw_hash2(vec2 cell) {
	return vec2(uw_pcg(uvec2(ivec2(cell) + ivec2(1 << 20)))) / 4294967295.0;
}

float uw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = uw_hash2(i).x;
	float b = uw_hash2(i + vec2(1.0, 0.0)).x;
	float c = uw_hash2(i + vec2(0.0, 1.0)).x;
	float d = uw_hash2(i + vec2(1.0, 1.0)).x;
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
float caustic_layer(vec2 p, vec2 drift, float soft) {
	p += drift;
	// Bend the cell walls, so no straight polygon edges show up close by.
	p += (vec2(uw_noise(p * 0.8), uw_noise(p * 0.8 + 17.0)) - 0.5) * 0.7;
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = uw_hash2(i + g);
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
	return exp(-edge * mix(11.0, 4.0, soft)) * (0.6 + 0.4 * uw_noise(p * 0.7)) * (1.0 - 0.5 * soft);
}

// Two layers drifting against each other; where both are bright, knots glow.
// Mesh about 0.4 m; softer and weaker with [param depth] below the surface.
float caustics(vec2 xz, float t, float full, float depth) {
	float soft = clamp(depth / 4.0, 0.0, 1.0);
	vec2 p = xz * 2.5;
	float a = caustic_layer(p, vec2(t * 0.21, t * 0.13), soft);
	if (full < 0.5) {
		return a * a * 0.9;
	}
	float b = caustic_layer(p * 1.13 + 7.3, vec2(-t * 0.17, t * 0.19), soft);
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
