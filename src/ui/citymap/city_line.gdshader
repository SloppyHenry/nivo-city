shader_type canvas_item;
// Streets and houses of the city map: CUSTOM0.x widens a line so it keeps a least width on
// screen, CUSTOM0.y is the scale from which a shape shows. UV is the offset to the edge (m).

// Pixels per metre, on a 1280 px wide screen.
uniform float ppm = 1.0;

void vertex() {
	VERTEX += UV * max(1.0, CUSTOM0.x / ppm);
	if (CUSTOM0.y > 0.0) {
		COLOR.a *= smoothstep(CUSTOM0.y * 0.75, CUSTOM0.y, ppm);
	}
}

void fragment() {
	COLOR = COLOR;
}
