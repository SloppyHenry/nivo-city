shader_type spatial;
// Water plants: dark teal, swaying slowly with height, each one a little out of step.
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
	VERTEX.x += sin(TIME * 0.9 + phase) * bend;
	VERTEX.z += cos(TIME * 0.7 + phase * 1.3) * bend * 0.6;
}

void fragment() {
	ALBEDO = mix(color.rgb, tip.rgb, up);
	ROUGHNESS = 0.8;
}
