// Neon Pixel City – ticker bands of the Broadway islands (material prefix "laufschrift").
// UV.x = 0..1 once around the building (reads correctly from outside), UV.y = 0..1 over the 1.5 m band.
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D text : source_color, filter_nearest, repeat_enable;
// how many times the text texture fits around the building (band length / text length)
uniform float repeats = 4.0;
// text widths per second; negative = other direction
uniform float speed = 0.25;
uniform float brightness = 2.5;

void fragment() {
	vec2 uv = vec2(UV.x * repeats - TIME * speed, UV.y);
	ALBEDO = texture(text, uv).rgb * brightness;
}
