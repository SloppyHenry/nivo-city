shader_type spatial;
render_mode unshaded, cull_disabled;
// Gelände: vorgeschattete Eckpunktfarben, aufgehellt, mit Höhenlinien (alle 4 m), damit
// Hänge, Einschnitte und Dämme in der Nacht lesbar sind. Böschungen (COLOR.a = Steilheit)
// sind erdfarben und mit feinen Höhenlinien (alle 0,5 m) schraffiert.

uniform vec3 line_color : source_color = vec3(0.13, 0.9, 1.0);
uniform vec3 slope_color : source_color = vec3(1.0, 0.45, 0.12);
uniform float gain = 2.6;
uniform float interval = 4.0;
uniform float slope_interval = 0.5;
varying float h;

float contour(float t) {
	float d = abs(fract(t + 0.5) - 0.5) / max(fwidth(t), 0.0001);
	return 1.0 - smoothstep(0.0, 1.4, d);
}

void vertex() {
	h = VERTEX.y;
}

void fragment() {
	float line = contour(h / interval);
	line *= smoothstep(0.6, 1.6, h);
	float steep = COLOR.a;
	vec3 base = pow(COLOR.rgb, vec3(2.2)) * gain;
	base = mix(base, slope_color * 0.45, steep * 0.8);
	float hatch = contour(h / slope_interval) * steep;
	ALBEDO = mix(base, line_color * 0.5, line * 0.55);
	ALBEDO = mix(ALBEDO, slope_color, hatch * 0.75);
}
