// The wind's own waves ([WaterChop], same numbers): one long swell and two shorter waves that
// run as fast as the waves of the field, so the field can throw them back at walls and hulls.
// Long crests are bent sideways, so no straight stripes show.

const float CHOP_WIND = 0.6;
const vec3 CHOP_SWELL = vec3(0.0, 7.3, 1.0);
const vec3 CHOP_A = vec3(0.55, 3.1, 0.42);
const vec3 CHOP_B = vec3(-0.7, 1.9, 0.22);
const float CHOP_SWELL_SPEED = 2.2;

float chop_top(float wind) {
	return mix(0.018, 0.07, clamp(wind, 0.0, 1.0));
}

// Speed in m/s of the field's waves: sqrt(c²) texels per step, 30 steps per second.
float chop_speed(float texel) {
	return 0.67082 * max(texel, 0.0625) * 30.0;
}

vec2 chop_dir(float turn) {
	return vec2(cos(CHOP_WIND + turn), sin(CHOP_WIND + turn));
}

float chop_phase(vec2 p, vec3 w, float speed, float t) {
	vec2 d = chop_dir(w.x);
	float along = dot(p, d);
	float bend = 1.1 * sin(0.31 * dot(p, vec2(d.y, -d.x)) + 0.11 * along);
	return 6.2831853 / w.y * (along - speed * t) + bend;
}

// Height in m of the two shorter waves.
float chop_height(vec2 p, float t, float wind, float speed) {
	float h = sin(chop_phase(p, CHOP_A, speed, t)) * CHOP_A.z;
	h += sin(chop_phase(p, CHOP_B, speed, t)) * CHOP_B.z;
	return h * chop_top(wind);
}

vec2 chop_part(vec2 p, vec3 w, float speed, float t) {
	return chop_dir(w.x) * cos(chop_phase(p, w, speed, t)) * w.z * 6.2831853 / w.y;
}

// World slope of all three; `near` 0..1 takes the shortest one away in the distance.
vec2 chop_slope(vec2 p, float t, float wind, float speed, float near) {
	vec2 s = chop_part(p, CHOP_SWELL, CHOP_SWELL_SPEED, t) + chop_part(p, CHOP_A, speed, t);
	if (near > 0.0) {
		s += chop_part(p, CHOP_B, speed, t) * near;
	}
	return s * chop_top(wind);
}
