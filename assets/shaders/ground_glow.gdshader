// Additiver Lichtfleck am Boden unter Laternen (MultiMesh auf einer Ebene).
// Instanzfarbe = Lichtfarbe; zum Rand hin quadratisch ausgeblendet.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float opacity = 0.42;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	float fade = (1.0 - d) * (1.0 - d);
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * opacity;
}
