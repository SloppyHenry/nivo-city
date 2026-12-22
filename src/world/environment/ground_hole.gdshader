shader_type spatial;
// Flat ground of the surroundings (WorldGround) with holes where the city water is deep,
// so the river and lake beds below it can be seen.
render_mode cull_disabled;

uniform vec4 color : source_color = vec4(0.07, 0.11, 0.09, 1.0);
uniform sampler2D deep : filter_nearest, repeat_disable;
// xz of the mask's corner and its size in m.
uniform vec2 mask_origin = vec2(0.0);
uniform vec2 mask_size = vec2(1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (world_xz - mask_origin) / mask_size;
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0 && texture(deep, uv).r > 0.5) {
		discard;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = 1.0;
}
