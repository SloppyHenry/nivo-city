shader_type spatial;
// Flat ground of the surroundings (WorldGround) with holes where the city water is deep and
// over the beds of map waters (GroundCut), so the beds below it can be seen.
render_mode cull_disabled;

uniform vec4 color : source_color = vec4(0.07, 0.11, 0.09, 1.0);
uniform sampler2D deep : filter_nearest, repeat_disable;
// xz of the mask's corner and its size in m.
uniform vec2 mask_origin = vec2(0.0);
uniform vec2 mask_size = vec2(0.0);
uniform sampler2D map_deep : filter_nearest, repeat_disable;
uniform vec2 map_origin = vec2(0.0);
uniform vec2 map_size = vec2(0.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

bool open(sampler2D mask, vec2 origin, vec2 size) {
	vec2 at = world_xz - origin;
	if (any(lessThanEqual(at, vec2(0.0))) || any(greaterThanEqual(at, size))) {
		return false;
	}
	return textureLod(mask, at / size, 0.0).r > 0.5;
}

void fragment() {
	if (open(deep, mask_origin, mask_size) || open(map_deep, map_origin, map_size)) {
		discard;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = 1.0;
}
