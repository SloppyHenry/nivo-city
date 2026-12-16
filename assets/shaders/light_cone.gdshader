// Soft light cone below a street lamp head (MultiMesh of an open cylinder).
// Instance color = lamp color. Bright at the head, fading toward the ground,
// soft at the silhouette, so it reads as light in hazy air, not as a solid.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float opacity = 0.022;
// Cones farther than this fade out (they would only add a flat haze).
uniform float fade_end = 45.0;

varying float cam_dist;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cam_dist = length(world - CAMERA_POSITION_WORLD);
}

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	float down = 1.0 - UV.y;
	float height = down * down;
	float near = smoothstep(1.5, 5.0, cam_dist);
	float far = 1.0 - smoothstep(fade_end * 0.4, fade_end, cam_dist);
	ALBEDO = srgb_to_linear(COLOR.rgb) * edge * height * near * far * opacity;
}
