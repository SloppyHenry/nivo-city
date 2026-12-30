shader_type spatial;
render_mode cull_disabled, depth_draw_never, vertex_lighting;
// Panes of a subway car, clear or with an etched picture. Light per corner is enough for them:
// one looks through many panes at once.

#include "zug_teile.gdshaderinc"

uniform sampler2D picture : source_color, filter_nearest_mipmap, repeat_disable;

void vertex() {
	move_part(int(UV2.x + 0.5), VERTEX, NORMAL, TANGENT);
}

void fragment() {
	vec4 c = texture(picture, UV);
	if (c.a < 0.01) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.1;
}
