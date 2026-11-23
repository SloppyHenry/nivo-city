shader_type spatial;
render_mode unshaded, cull_disabled;
// Gelände: vorgeschattete Eckpunktfarben, aufgehellt, mit Höhenlinien (alle 4 m), damit
// Hänge, Einschnitte und Dämme in der Nacht lesbar sind.

uniform vec3 line_color : source_color = vec3(0.13, 0.9, 1.0);
uniform float gain = 2.6;
uniform float interval = 4.0;
varying float h;

void vertex() {
	h = VERTEX.y;
}

void fragment() {
	float t = h / interval;
	float d = abs(fract(t + 0.5) - 0.5) / max(fwidth(t), 0.0001);
	float line = 1.0 - smoothstep(0.0, 1.4, d);
	line *= smoothstep(0.6, 1.6, h);
	vec3 base = pow(COLOR.rgb, vec3(2.2)) * gain;
	ALBEDO = mix(base, line_color * 0.5, line * 0.55);
}
