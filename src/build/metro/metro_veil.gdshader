shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_mix, depth_draw_never;
// Darkens the city while the subway is shown: lies behind everything of `metro_xray` and in
// front of all the rest (see FRONT there).

uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float show : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.149, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * show;
}
