// Depth of a room for its picture (`tools/dev/innenraum/laden_bild.gd`): a square in front of the
// camera shows how deep behind the front of the room things stand (0..1).
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_test_disabled, depth_draw_never;

uniform sampler2D depth : hint_depth_texture, filter_nearest;
// Distance of the camera from the front of the room, and depth of the room (m).
uniform float eye = 5.0;
uniform float deep = 6.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	ALBEDO = vec3(clamp((-view.z / view.w - eye) / deep, 0.0, 1.0));
}
