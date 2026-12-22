shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Window pane of the own apartment: shows a picture taken at the apartment's real place in
// the city. The picture is looked up by viewing direction, so the view shifts while walking
// although the picture itself is only refreshed now and then ([HomeWindow]).

// Linear HDR picture.
uniform sampler2D view : filter_linear, repeat_disable;
// tan of half the picture's opening angle, horizontal and vertical.
uniform vec2 spread = vec2(1.6, 0.9);
uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 0.9;

void fragment() {
	vec3 ray = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	// Room space: the picture looks along +z, its right side is -x.
	ray = normalize(transpose(mat3(MODEL_MATRIX)) * ray);
	float half_h = atan(spread.x);
	float yaw = abs(atan(-ray.x, ray.z));
	float side = ray.x > 0.0 ? -1.0 : 1.0;
	// Steeper than the picture reaches (corner windows): fold back into it.
	float folded = mod(yaw, 4.0 * half_h);
	if (folded > 2.0 * half_h) {
		folded = 4.0 * half_h - folded;
	}
	if (folded > half_h) {
		folded = 2.0 * half_h - folded;
	}
	float flat_len = max(length(ray.xz), 0.05);
	float u = side * tan(folded) / spread.x;
	float v = ray.y / flat_len / max(cos(folded), 0.2) / spread.y;
	vec2 uv = vec2(0.5 + 0.5 * u, 0.5 - 0.5 * clamp(v, -0.98, 0.98));
	ALBEDO = texture(view, uv).rgb * tint * strength;
}
