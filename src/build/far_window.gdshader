shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Fernstufe der Gebäude: Quader je Kachel mit Fensterlicht (nur emissiv, kein Licht).

uniform vec3 window_warm : source_color = vec3(1.0, 0.83, 0.54);
uniform vec3 window_cool : source_color = vec3(0.56, 0.91, 1.0);
uniform float energy = 1.6;
uniform float cell = 3.2;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float side = step(abs(n.y), 0.5);
	vec2 uv = vec2(wpos.x + wpos.z, wpos.y) / cell;
	vec2 id = floor(uv);
	vec2 f = fract(uv);
	float lit = step(0.45, hash(id));
	float pane = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
	float warm = step(0.5, hash(id + 7.3));
	EMISSION = mix(window_cool, window_warm, warm) * lit * pane * side * energy * step(2.0, wpos.y);
}
