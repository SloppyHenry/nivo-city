shader_type canvas_item;
// Rounded glass box of the menus: fill, border and outer glow each run as a
// diagonal gradient from violet (left) to blue (right). Signed distance keeps
// border and glow exactly on the rounded contour.

uniform vec2 box_size = vec2(100.0, 24.0);
uniform float pad = 8.0;
uniform float radius = 6.0;
uniform float border_w = 1.0;
uniform vec4 fill_a : source_color = vec4(0.10, 0.05, 0.20, 0.9);
uniform vec4 fill_b : source_color = vec4(0.05, 0.06, 0.20, 0.9);
uniform vec4 border_a : source_color = vec4(0.63, 0.36, 1.0, 0.8);
uniform vec4 border_b : source_color = vec4(0.40, 0.55, 1.0, 0.8);
uniform vec4 glow_a : source_color = vec4(0.63, 0.36, 1.0, 0.5);
uniform vec4 glow_b : source_color = vec4(0.30, 0.50, 1.0, 0.5);
uniform float glow_spread = 4.0;
uniform float sheen = 0.06;

float sd_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// "top" over "below"; weighted by alpha, so the glow colour does not tint see-through glass.
vec4 over(vec4 below, vec4 top) {
	float a = top.a + below.a * (1.0 - top.a);
	return vec4((top.rgb * top.a + below.rgb * below.a * (1.0 - top.a)) / max(a, 0.0001), a);
}

void fragment() {
	vec2 total = box_size + vec2(pad * 2.0);
	vec2 pos = UV * total - total * 0.5;
	vec2 hb = box_size * 0.5;
	float d = sd_box(pos, hb, min(radius, min(hb.x, hb.y)));
	vec2 uv = clamp((pos + hb) / max(box_size, vec2(1.0)), 0.0, 1.0);
	// Diagonal gradient: mostly left to right, a little top to bottom.
	float t = clamp(uv.x * 0.8 + uv.y * 0.2, 0.0, 1.0);
	float aa = 0.6;
	vec4 fill = mix(fill_a, fill_b, t);
	vec4 edge = mix(border_a, border_b, t);
	vec4 glow = mix(glow_a, glow_b, t);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	// Light from the top and a faint inner rim glow.
	vec3 rgb = fill.rgb + vec3(exp(-uv.y * 4.0) * sheen)
		+ edge.rgb * smoothstep(-4.0, 0.0, d) * sheen * 1.6;
	float bmask = 1.0 - smoothstep(border_w * 0.5 - aa, border_w * 0.5 + aa, abs(d + border_w * 0.5));
	float outer = max(d, 0.0);
	float g = exp(-outer / max(glow_spread, 0.1)) * step(-0.5, d)
		* (1.0 - smoothstep(pad * 0.6, pad, outer));
	vec4 col = vec4(glow.rgb, glow.a * g);
	float fa = fill.a * inside;
	col = over(col, vec4(rgb, fa));
	float ba = edge.a * bmask;
	col = over(col, vec4(edge.rgb, ba));
	COLOR = col;
}
