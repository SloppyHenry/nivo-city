// Colored light of a neon sign on the ground in front of the house (CityNeon), a plane per sign.
// Wet ground carries it further and brighter; UV.y = 0 at the wall.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

global uniform vec4 weather;
uniform float opacity = 0.2;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float wet = clamp(weather.x, 0.0, 1.0);
	float side = 1.0 - smoothstep(0.1, 1.0, abs(UV.x - 0.5) * 2.0);
	float ahead = 1.0 - smoothstep(0.0, mix(0.7, 1.0, wet), UV.y);
	ALBEDO = srgb_to_linear(COLOR.rgb) * side * ahead * ahead * opacity * mix(0.7, 1.3, wet);
}
