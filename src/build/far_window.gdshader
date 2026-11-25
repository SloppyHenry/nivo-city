shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Fernstufe der Gebäude: Quader in der mittleren Farbe des Nah-Modells, sparsames Fensterlicht (warm/kühl)
// und Neon-Akzente an der Oberkante hoher Häuser. UV.x = Oberkante (m), UV.y = Akzent-Zufall.

uniform vec3 window_warm : source_color = vec3(1.0, 0.83, 0.54);
uniform vec3 window_cool : source_color = vec3(0.56, 0.91, 1.0);
uniform vec3 accent_a : source_color = vec3(1.0, 0.18, 0.82);
uniform vec3 accent_b : source_color = vec3(0.13, 0.9, 1.0);
uniform vec3 accent_c : source_color = vec3(0.63, 0.36, 1.0);
uniform float energy = 1.1;
// Farbe der Quader = mittlere Farbe des Nah-Modells; Verstärkung nur, was das Licht fehlt (keine Schatten).
uniform float roof_gain = 1.0;
uniform float wall_gain = 1.0;
uniform float cell = 3.6;
uniform float accent_min_height = 38.0;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float side = step(abs(n.y), 0.5);
	ALBEDO = mix(COLOR.rgb * roof_gain, COLOR.rgb * wall_gain, side);
	ROUGHNESS = 1.0;
	vec2 uv = vec2(wpos.x + wpos.z, wpos.y) / cell;
	vec2 id = floor(uv);
	vec2 f = fract(uv);
	float lit = step(0.58, hash(id));
	float pane = step(0.25, f.x) * step(f.x, 0.75) * step(0.3, f.y) * step(f.y, 0.7);
	float warm = step(0.45, hash(id + 7.3));
	vec3 glow = mix(window_cool, window_warm, warm) * lit * pane * energy * step(3.0, wpos.y);
	float top = UV.x;
	float on_edge = step(accent_min_height, top) * step(top - wpos.y, 1.6) * step(0.01, top - wpos.y + 1.0);
	vec3 accent = UV.y < 0.34 ? accent_a : (UV.y < 0.67 ? accent_b : accent_c);
	EMISSION = glow * side + accent * on_edge * side * 1.5;
}
