// Light of the street lamps on a car with plain materials (LampLight.lay_on), as a last pass over
// it: brightens the color below, so the paint keeps its tone.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://assets/shaders/lamp_light.gdshaderinc"

uniform float strength = 1.6;

void fragment() {
	vec3 light = lamp_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = vec3(1.0) + light * strength;
}
