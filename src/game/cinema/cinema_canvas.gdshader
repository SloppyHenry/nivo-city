shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Picture of the film, black beside it. `fit` is the size of the screen measured in pictures.
uniform sampler2D film : source_color, filter_linear, repeat_disable;
uniform vec2 fit = vec2(1.0);

void fragment() {
	vec2 at = (UV - 0.5) * fit + 0.5;
	vec2 inside = step(vec2(0.0), at) * step(at, vec2(1.0));
	ALBEDO = texture(film, at).rgb * inside.x * inside.y;
}
