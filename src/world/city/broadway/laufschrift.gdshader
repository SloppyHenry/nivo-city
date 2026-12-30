// Ticker bands of the Broadway islands (material prefix "laufschrift").
// UV.x = 0..1 once around the building (reads correctly from outside), UV.y = 0..1 over the band.
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D text : source_color, filter_nearest, repeat_enable;
// How many times the text fits around the building (length of the band / length of the text).
uniform float repeats = 1.0;
// Text widths per second; 0 stands still.
uniform float speed = 0.05;
uniform float brightness = 1.3;

void fragment() {
	ALBEDO = texture(text, vec2(UV.x * repeats + TIME * speed, UV.y)).rgb * brightness;
}
