// Autoboden-Licht: Lichtkegel und Rücklichtfleck als eine MultiMesh-Ebene je
// Auto, zwei Instanzen. INSTANCE_CUSTOM: r = Energie, g = Modus (0 Kegel,
// 1 Fleck), b = Deckkraft. Instanzfarbe = Lichtfarbe.
// Kegel: Trapez, am Auto 0,2 und am Ende 0,5 der Meshbreite, Abfall nach vorn.
// Fleck: radiale Fallkurve wie in ground_glow.gdshader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

varying float energy;
varying float mode;
varying float opacity;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	energy = INSTANCE_CUSTOM.r;
	mode = INSTANCE_CUSTOM.g;
	opacity = INSTANCE_CUSTOM.b;
}

void fragment() {
	float t = UV.y;
	float mask = 1.0;
	float fade = 1.0;
	if (mode < 0.5) {
		// Kegel: die Breite ist hinten 0,2 und vorn 0,5 der Meshbreite.
		float half_w = mix(0.2, 0.5, t);
		mask = clamp((half_w - abs(UV.x - 0.5)) * 8.0, 0.0, 1.0);
		// Der Abfall ist gerade, sonst ist der Kegel nach 4 m schon weg.
		fade = 1.0 - t;
	} else {
		// Fleck: Fallkurve wie beim Laternenfleck.
		float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
		fade = clamp(1.0 - 1.3 * d, 0.0, 1.0);
	}
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * mask * opacity * energy;
}
