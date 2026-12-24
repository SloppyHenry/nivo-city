shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Subway below the city: drawn in front of everything above it, but still sorted correctly
// within itself, because its depth is squeezed into the range right before the camera.
// UV.x is how much a part shines by itself.

uniform float show : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.0);

// The veil (`metro_veil`) lies right behind it.
const float FRONT = 0.15;
const vec3 SHINE = vec3(0.35, 0.86, 0.37);

varying vec3 up;

void vertex() {
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	int step_no = (cell.x * 5 + cell.y * 11 + (cell.x ^ cell.y) * 3) % 16;
	if (float(step_no) + 0.5 > show * 16.0) {
		discard;
	}
	float light = mix(0.42 + 0.5 * abs(dot(normalize(up), SHINE)), 1.6, UV.x);
	ALBEDO = mix(COLOR.rgb * light, tint.rgb * (0.4 + 0.6 * light), tint.a);
	DEPTH = FRONT + (1.0 - FRONT) * FRAGCOORD.z;
}
