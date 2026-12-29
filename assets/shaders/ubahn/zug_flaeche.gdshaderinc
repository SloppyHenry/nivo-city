// Skin of a subway car: one picture sheet for everything solid, one for relief (red, green) and
// glow (blue). The first field of the sheet is the neon in the color of the line.

#include "zug_teile.gdshaderinc"

uniform sampler2D picture : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D relief : filter_nearest_mipmap, repeat_disable;
const float FIELD = 16.0 / 2048.0;
const float FULL_GLOW = 1.25;

instance uniform vec4 neon : source_color, instance_index(8) = vec4(0.08, 0.72, 0.66, 1.0);

void vertex() {
	move_part(int(UV2.x + 0.5), VERTEX, NORMAL, TANGENT);
}

void skin(vec2 uv, out vec3 albedo, out vec3 glow, out vec3 normal_map) {
	vec3 color = uv.x < FIELD && uv.y < FIELD ? neon.rgb : texture(picture, uv).rgb;
	vec3 r = texture(relief, uv).rgb;
	albedo = color * (1.0 - 0.75 * r.b);
	glow = color * r.b * FULL_GLOW;
	normal_map = vec3(r.rg, 1.0);
}
