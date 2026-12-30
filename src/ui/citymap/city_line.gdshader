shader_type canvas_item;
// Streets and houses of the city map: CUSTOM0.x widens a line so it keeps a least width on
// screen, CUSTOM0.y is the scale from which a shape shows. UV is the offset to the edge (m).
// Houses grow when zoomed in: CUSTOM0.z is their full shift (m), CUSTOM0.w = 1 fades with it.

// Pixels per metre, on a 1280 px wide screen.
uniform float ppm = 1.0;
// Scales between which the houses grow.
const vec2 GROW = vec2(0.85, 1.5);

void vertex() {
	float grown = smoothstep(GROW.x, GROW.y, ppm);
	VERTEX += UV * max(1.0, CUSTOM0.x / ppm);
	VERTEX.y += CUSTOM0.z * grown;
	COLOR.a *= mix(1.0, grown * grown, CUSTOM0.w);
	if (CUSTOM0.y > 0.0) {
		COLOR.a *= smoothstep(CUSTOM0.y * 0.75, CUSTOM0.y, ppm);
	}
}

void fragment() {
	COLOR = COLOR;
}
