// Screen space reflection of the water (full level only).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

const int STEPS = 22;
const int REFINE = 4;
const float FIRST_STEP = 0.35;
const float GROWTH = 1.32;
// Share of the picture over which a reflection fades out towards the border.
const float BORDER = 0.14;

vec2 to_screen(vec3 v, mat4 projection) {
	vec4 c = projection * vec4(v, 1.0);
	return c.xy / c.w * 0.5 + 0.5;
}

// 1 in the middle of the screen, fading to 0 at its border.
float inside(vec2 uv) {
	vec2 rim = smoothstep(vec2(0.0), vec2(BORDER), uv) * smoothstep(vec2(0.0), vec2(BORDER), 1.0 - uv);
	return rim.x * rim.y;
}

// Picture above and below uv: a light on moving water is a long streak, not a dot.
vec3 streak(vec2 uv, float spread) {
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb * 0.34;
	c += textureLod(screen_tex, uv + vec2(0.0, spread), 0.0).rgb * 0.21;
	c += textureLod(screen_tex, uv - vec2(0.0, spread), 0.0).rgb * 0.21;
	c += textureLod(screen_tex, uv + vec2(0.0, spread * 2.2), 0.0).rgb * 0.12;
	c += textureLod(screen_tex, uv - vec2(0.0, spread * 2.2), 0.0).rgb * 0.12;
	return c;
}

// Reflected picture along `dir` (view space) from `from`; a = 0 where there is sky or nothing.
// `beyond` = how far the way leads out of the screen (0..1): only there the pictures of the
// surroundings may fill in, inside the screen both would show the same house twice.
vec4 trace(vec3 from, vec3 dir, float jitter, mat4 projection, mat4 inv_projection,
		out float beyond) {
	float len = FIRST_STEP * (1.0 + 0.32 * jitter);
	float before = 0.0;
	float at = len;
	bool hit = false;
	vec2 last = vec2(0.5);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = from + dir * at;
		vec2 uv = to_screen(p, projection);
		last = p.z > -0.05 ? vec2(0.0) : uv;
		if (p.z > -0.05 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			break;
		}
		float behind = depth_at(uv, inv_projection) - p.z;
		if (behind > 0.0 && behind < len * 1.5 + 0.3) {
			hit = true;
			break;
		}
		before = at;
		len *= GROWTH;
		at += len;
	}
	beyond = 1.0 - inside(last);
	if (!hit) {
		return vec4(0.0);
	}
	for (int i = 0; i < REFINE; i++) {
		float mid = (before + at) * 0.5;
		vec3 p = from + dir * mid;
		if (depth_at(to_screen(p, projection), inv_projection) > p.z) {
			at = mid;
		} else {
			before = mid;
		}
	}
	vec2 uv = to_screen(from + dir * at, projection);
	beyond = 1.0 - inside(uv);
	return vec4(streak(uv, 0.012), 1.0 - beyond);
}
