// Cells where a map has a sea of its own instead of the city water (size 0 = none).
uniform sampler2D sea_cells : filter_nearest, repeat_disable;
uniform vec2 sea_origin = vec2(0.0);
uniform vec2 sea_size = vec2(0.0);

bool other_sea(vec2 p) {
	if (sea_size.x <= 0.0) {
		return false;
	}
	vec2 uv = (p - sea_origin) / sea_size;
	return uv == clamp(uv, vec2(0.0), vec2(1.0)) && textureLod(sea_cells, uv, 0.0).r > 0.5;
}
