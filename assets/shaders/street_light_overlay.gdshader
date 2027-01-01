// Light of lamps, signs and windows on a plain material of the streets (StreetLight.put_on), as a
// last pass over it: adds what a surface of this color throws back.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

#include "res://assets/shaders/car_light.gdshaderinc"

uniform vec4 color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float strength = 6.0;
// Headlights close by on white paint: kept below glaring.
const float CAR_ON_GROUND = 0.45;

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
	// Curbs and paths are ground, figures (weaker light) keep their colors.
	vec3 own = strength > 3.0 ? sl_ground(color.rgb) : color.rgb;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 light = street_light(p, n, up, 1.0, 0.0).spread;
	light += car_light(p, n, up, 1.0, 0.0).spread * (strength > 3.0 ? CAR_ON_GROUND : 1.0);
	ALBEDO = own * light * strength;
}
