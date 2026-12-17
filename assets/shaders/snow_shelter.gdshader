// Depth pass of SnowShelter: drawn full-screen in front of the orthographic
// top-down camera, it writes the distance from the camera to the topmost
// surface, divided by `far` (0..1), into red. Black background = nothing.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float far = 600.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float dist = -view.z / view.w;
	// Reverse-Z: d == 0 is the far plane (sky, nothing below).
	float v = d <= 0.0 ? 1.0 : clamp(dist / far, 0.0, 1.0);
	ALBEDO = vec3(v);
}
