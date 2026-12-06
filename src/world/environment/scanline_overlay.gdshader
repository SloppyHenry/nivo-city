// Scanline overlay over the upscaled pixel view:
// every second render row is darkened slightly.
shader_type canvas_item;

uniform vec4 line_color : source_color;
uniform float strength = 0.35;
uniform float rows = 360.0;

void fragment() {
	float line = mod(floor(UV.y * rows), 2.0);
	COLOR = vec4(line_color.rgb, line * strength);
}
