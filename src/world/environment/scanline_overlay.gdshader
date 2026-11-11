// Scanline-Overlay über der hochskalierten Pixelansicht:
// jede zweite Render-Zeile wird leicht abgedunkelt.
shader_type canvas_item;

uniform vec4 line_color : source_color;
uniform float strength = 0.35;
uniform float rows = 360.0;

void fragment() {
	float line = mod(floor(UV.y * rows), 2.0);
	COLOR = vec4(line_color.rgb, line * strength);
}
