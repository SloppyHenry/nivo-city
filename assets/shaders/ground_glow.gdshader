// Additive light spot on the ground under street lamps (MultiMesh on a plane).
// Instance color = light color; fades out quadratically towards the edge.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float opacity = 0.42;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	// The falloff follows the look reference: 1 in the center, 0.35 at half the radius.
	float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	float fade = clamp(1.0 - 1.3 * d, 0.0, 1.0);
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * opacity;
}
