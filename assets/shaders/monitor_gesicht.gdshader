// Monitor-Gesicht: Pixel-Ausdruck aus dem Masken-Atlas (R = Vordergrund, G = Akzent), Farbe je Figur.
shader_type spatial;
render_mode cull_back;

uniform sampler2D atlas : filter_nearest, hint_default_black;
uniform ivec2 atlas_zellen = ivec2(6, 4);
uniform ivec2 pixel = ivec2(16, 12);
uniform float scanlines : hint_range(0.0, 1.0) = 0.4;
uniform float flackern : hint_range(0.0, 0.3) = 0.04;
instance uniform int zelle = 0;
instance uniform vec3 farbe : source_color = vec3(0.13, 0.9, 1.0);
instance uniform vec3 akzent : source_color = vec3(1.0, 0.18, 0.82);
instance uniform float helligkeit = 4.0;
instance uniform float stoerung : hint_range(0.0, 1.0) = 0.0;   // 1 = kurz Bildstörung (Treffer, Schreck)

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 z = vec2(atlas_zellen);
	vec2 lokal = clamp(fract(UV * z * 0.99999 + 0.000005), 0.0, 1.0);   // GLB-UV zeigt auf eine Zelle
	float zeile = floor(lokal.y * float(pixel.y));
	lokal.x += stoerung * (h(vec2(zeile, floor(TIME * 20.0))) - 0.5) * 0.3;
	vec2 zelle_xy = vec2(float(zelle % atlas_zellen.x), float(zelle / atlas_zellen.x));
	vec4 m = texture(atlas, (zelle_xy + clamp(lokal, 0.0, 0.999)) / z);
	vec3 c = farbe * m.r + akzent * m.g;
	vec3 hinten = farbe * 0.05 * (mod(zeile, 2.0) > 0.5 ? 1.0 - scanlines : 1.0);
	c = max(c, hinten);
	float fl = 1.0 + flackern * sin(TIME * 53.0 + h(UV) * 6.28);
	ALBEDO = vec3(0.01);
	ROUGHNESS = 0.15;
	EMISSION = c * helligkeit * fl;
}
