// Gelände der großen Karte bei Nacht: Vertexfarben (Landnutzung), Mond-Schimmer
// auf den dem Mond zugewandten Flächen, leuchtende Höhenlinien und Schnee.
// Die Farben setzt TerrainMaterial aus NeonPalette.
shader_type spatial;
// Ohne das kräftige Umgebungslicht der Stadt: sonst wäscht es die Hänge flach.
render_mode cull_back, specular_disabled, ambient_light_disabled;

uniform float albedo_gain = 1.0;
// Eigene schwache Grundhelligkeit statt des Umgebungslichts (Schattenseite).
uniform vec4 fill_color : source_color;
uniform float fill_energy = 0.3;
// Himmelslicht von oben (Mondhimmel), additiv und unabhängig von der sehr
// dunklen Bodenfarbe; gewichtet mit der Neigung nach oben.
uniform float sky_sheen = 0.04;
uniform vec4 moon_color : source_color;
// Richtung zum Mond (Welt, normiert).
uniform vec3 moon_direction = vec3(-0.53, 0.42, -0.71);
// Wie stark die zum Mond gewandten Flächen von selbst schimmern.
uniform float moon_sheen = 0.3;
uniform vec4 contour_color : source_color;
uniform vec4 contour_major_color : source_color;
uniform float contour_energy = 0.8;
uniform float contour_major_energy = 1.6;
// Linienabstand in Metern über Meer und jede wievielte Linie kräftiger ist.
uniform float contour_spacing = 50.0;
uniform float major_every = 5.0;
// Meereshöhe von Welt-y 0 (HeightField.DATUM).
uniform float datum = 212.0;
// Ab hier (über Meer) wird Schnee heller, bis snow_from + snow_range voll.
uniform float snow_from = 1650.0;
uniform float snow_range = 250.0;
uniform float snow_sheen = 0.6;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// 1 auf einer Linie im Abstand 1 (in Einheiten von [d]), etwa ein Pixel breit;
// blendet aus, wenn die Linien auf dem Bild dichter als ~4 Pixel liegen.
float contour(float d) {
	float w = fwidth(d);
	float line = 1.0 - smoothstep(0.5 * w, 1.5 * w, abs(fract(d + 0.5) - 0.5));
	return line * (1.0 - smoothstep(0.12, 0.3, w));
}

void fragment() {
	vec3 base = COLOR.rgb * albedo_gain;
	ALBEDO = base;
	ROUGHNESS = 1.0;
	float facing = max(dot(normalize(world_normal), normalize(moon_direction)), 0.0);
	float sea = world_pos.y + datum;
	float snow = clamp((sea - snow_from) / snow_range, 0.0, 1.0);
	float up = max(normalize(world_normal).y, 0.0);
	vec3 glow = fill_color.rgb * (base * fill_energy + sky_sheen * up);
	glow += moon_color.rgb * base * facing * mix(moon_sheen, snow_sheen, snow);
	float d = sea / contour_spacing;
	float minor = contour(d);
	float major = contour(d / major_every);
	glow += contour_color.rgb * contour_energy * minor * (1.0 - major);
	glow += contour_major_color.rgb * contour_major_energy * major;
	EMISSION = glow;
}
