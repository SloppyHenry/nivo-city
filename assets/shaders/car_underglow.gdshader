// Underglow of a tuned car: a soft rounded patch of light on the road below it. The quad lies
// flat, UV 0..1; `kern` is the share of the quad that the car itself covers.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 farbe : source_color = vec4(1.0);
uniform vec2 kern = vec2(0.55, 0.8);
uniform float kraft = 0.75;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	vec2 out_of_car = max(p - kern, 0.0) / max(1.0 - kern, vec2(0.001));
	float fall = clamp(1.0 - length(out_of_car), 0.0, 1.0);
	ALBEDO = farbe.rgb * kraft;
	ALPHA = fall * fall;
}
