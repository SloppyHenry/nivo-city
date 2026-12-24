// Picture of one vinyl in the workshop: a part of the atlas in the motif's own colours.
shader_type canvas_item;

// Upper left corner and size in the atlas (pixels).
uniform vec4 teil = vec4(0.0, 0.0, 192.0, 72.0);
uniform vec4 farben[3] : source_color;

void fragment() {
	ivec2 p = ivec2(teil.xy + floor(clamp(UV, 0.0, 0.9999) * teil.zw));
	int an = int(texelFetch(TEXTURE, p, 0).r * 3.0 + 0.5);
	COLOR = an == 0 ? vec4(0.0) : farben[an - 1];
}
