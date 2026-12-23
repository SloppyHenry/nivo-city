shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Laser beam: a ribbon along +y that always turns its face to the camera. Instance color =
// light, alpha = brightness.

uniform float half_width = 0.022;
uniform float strength = 2.2;

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 way = MODEL_MATRIX[1].xyz;
	vec3 at = start + way * (VERTEX.y + 0.5);
	vec3 side = cross(way, CAMERA_POSITION_WORLD - at);
	side = side / max(length(side), 1e-5);
	// Never thinner than about a pixel, or it breaks up in the distance.
	float wide = max(half_width, 0.0016 * distance(CAMERA_POSITION_WORLD, at));
	at += side * VERTEX.x * wide;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0));
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float core = smoothstep(0.55, 1.0, across);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), core * 0.5) * (COLOR.a * strength * across * across);
}
