// Neon signs, roof letters and billboards on houses (CityNeon): a unit box per sign, the picture
// on both large faces (local z). INSTANCE_CUSTOM: r = picture in the atlas, g = 0 steady or phase
// of a slow swell, b = 1 with a glowing rim, a = strength of the picture. Instance
// color = rim.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
// Place of every picture in the atlas (0..1): x, y, width, height.
uniform vec4 pictures[160];
// Dying letter of every picture: its field (0..1 within the picture) and how it dies:
// 0 none, 1 flickers now and then, 2 nearly dead, 3 swells tiredly.
uniform vec4 letters[160];
uniform float dying[160];
// Share of the houses whose sign has its letter dying.
const float BROKEN = 0.25;
uniform float energy = 1.2;
uniform float swell = 1.0;
uniform float rim_m = 0.07;

varying flat int picture;
varying flat float level;
varying flat float strength;
varying flat float rim;
varying flat vec2 size_m;
varying flat float letter;
varying vec3 at;
varying vec3 face;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Light of a dying letter at time t: at most three changes a second, long quiet phases.
float glow_of(float t, int kind, float phase) {
	float beat = floor((t + phase * 9.0) / 2.4);
	if (kind == 3) {
		return 0.62 + 0.38 * sin((t * 0.8 + phase) * TAU) * (hash(beat + 3.0) > 0.3 ? 1.0 : 0.2);
	}
	bool on = hash(floor(floor(t * 6.0 + phase * 37.0) / 2.0)) > 0.45;
	if (kind == 1) {
		return hash(beat) > 0.45 ? (on ? 1.0 : 0.25) : 1.0;
	}
	return hash(beat + 11.0) > 0.6 ? (on ? 0.7 : 0.12) : 0.05;
}

void vertex() {
	picture = int(INSTANCE_CUSTOM.r + 0.5);
	float phase = INSTANCE_CUSTOM.g;
	level = 1.0 - swell * step(0.001, phase) * 0.35 * (0.5 + 0.5 * sin(TIME * 0.9 + phase * 40.0));
	rim = INSTANCE_CUSTOM.b;
	strength = INSTANCE_CUSTOM.a;
	size_m = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 stand = MODEL_MATRIX[3].xyz;
	float own = hash(floor(stand.x * 3.0) + floor(stand.z * 3.0) * 0.37);
	letter = 1.0;
	if (dying[picture] > 0.5 && own < BROKEN) {
		// Without flashing light the letter stays dim, it does not move.
		float still = dying[picture] > 1.5 && dying[picture] < 2.5 ? 0.05 : 1.0;
		letter = 0.1 + 0.9 * mix(still, glow_of(TIME, int(dying[picture] + 0.5), own / BROKEN), swell);
	}
	at = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 rim_light = srgb_to_linear(COLOR.rgb) * energy * rim;
	if (abs(face.z) < 0.5) {
		if (rim < 0.5) {
			discard;
		}
		ALBEDO = rim_light * 0.35 * level;
	} else {
		vec2 uv = vec2(at.x * sign(face.z) + 0.5, 0.5 - at.y);
		vec4 place = pictures[picture];
		vec4 c = texture(atlas, place.xy + clamp(uv, 0.002, 0.998) * place.zw);
		if (c.a < 0.5) {
			discard;
		}
		vec2 in_letter = (uv - letters[picture].xy) / max(letters[picture].zw, vec2(0.001));
		bool dead = all(greaterThan(in_letter, vec2(0.0))) && all(lessThan(in_letter, vec2(1.0)));
		if (dead && max(c.r, max(c.g, c.b)) > 0.045) {
			c.rgb *= letter;
		}
		vec2 edge = min(uv, 1.0 - uv) * size_m;
		float on_rim = 1.0 - step(rim_m, min(edge.x, edge.y));
		ALBEDO = mix(c.rgb * energy * strength, rim_light, on_rim * rim) * level;
	}
}
