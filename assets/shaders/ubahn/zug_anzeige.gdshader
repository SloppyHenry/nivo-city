shader_type spatial;
// Screens and signs of a train; every train has its own sheet ([MetroSigns]).

#include "zug_teile.gdshaderinc"

uniform sampler2D sheet : source_color, filter_nearest_mipmap, repeat_disable;

void vertex() {
	move_part(int(UV2.x + 0.5), VERTEX, NORMAL, TANGENT);
}

void fragment() {
	vec3 color = texture(sheet, UV).rgb;
	ALBEDO = color * 0.25;
	EMISSION = color;
	ROUGHNESS = 0.3;
}
