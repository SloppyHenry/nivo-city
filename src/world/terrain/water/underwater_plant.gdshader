shader_type spatial;
// Water plants: narrow pointed blades in dark blue-green, swaying slowly with height.
render_mode cull_disabled;

uniform vec4 color : source_color;
uniform vec4 tip : source_color;
uniform float sway = 0.18;

varying float up;

void vertex() {
	up = clamp(VERTEX.y / 1.2, 0.0, 1.0);
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = root.x * 0.7 + root.z * 0.4;
	float bend = up * up * sway;
	VERTEX.xz *= 0.45 * (1.0 - up * 0.85);  // narrow blades running to a point
	VERTEX.x += sin(TIME * 0.9 + phase) * bend;
	VERTEX.z += cos(TIME * 0.7 + phase * 1.3) * bend * 0.6;
}

void fragment() {
	ALBEDO = mix(color.rgb, tip.rgb, up);
	ROUGHNESS = 0.8;
}
