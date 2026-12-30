// Light of the street lamps on a car with plain materials (LampLight.lay_on), as a last pass over
// it: adds the light a surface of this color throws back, as the shaders of the other cars do.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

#include "res://assets/shaders/lamp_light.gdshaderinc"

uniform vec4 color : source_color = vec4(0.5, 0.5, 0.5, 1.0);

void fragment() {
	vec3 light = lamp_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = color.rgb * light;
}
