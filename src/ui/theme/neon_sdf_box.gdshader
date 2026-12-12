shader_type canvas_item;
// Exact mathematical Signed Distance Function (sdRoundedBox) Neon Glass + concentric glow.
// Guarantees crisp anti-aliased rounded borders and a perfectly contour-hugging glow.

uniform vec2 box_size = vec2(100.0, 24.0);
uniform float pad = 6.0;
uniform float radius = 6.0;
uniform float border_w = 1.0;
uniform vec4 fill_left : source_color = vec4(0.05, 0.03, 0.11, 0.86);
uniform vec4 fill_right : source_color = vec4(0.08, 0.05, 0.16, 0.86);
uniform vec4 border_col : source_color = vec4(0.13, 0.90, 1.0, 0.55);
uniform vec4 glow_col : source_color = vec4(0.63, 0.36, 1.0, 0.50);
uniform float glow_spread = 2.6;
uniform float inner_sheen = 0.08;

float sd_rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void fragment() {
	vec2 total = box_size + vec2(pad * 2.0);
	vec2 pos = UV * total - total * 0.5;
	vec2 half_b = box_size * 0.5;
	float r = min(radius, min(half_b.x, half_b.y));
	float d = sd_rounded_box(pos, half_b, r);
	// Local normalized coords inside the box (0..1)
	vec2 box_uv = clamp((pos + half_b) / max(box_size, vec2(1.0)), 0.0, 1.0);
	float aa = 0.6;

	// 1. Interior glass / gradient fill
	float inside_mask = 1.0 - smoothstep(-aa, aa, d);
	vec4 fill = mix(fill_left, fill_right, box_uv.x);
	float top_light = exp(-box_uv.y * 5.0) * inner_sheen;
	float edge_tint = smoothstep(-3.5, 0.0, d) * inner_sheen * 1.4;
	vec3 fill_rgb = fill.rgb + vec3(top_light) + border_col.rgb * edge_tint;

	// 2. Exact concentric 1px neon border sitting right on d == 0
	float half_bw = border_w * 0.5;
	float border_mask = 1.0 - smoothstep(half_bw - aa, half_bw + aa, abs(d + half_bw));

	// 3. Soft concentric outer glow hugging the exact rounded contour (d > 0)
	float outer_d = max(d, 0.0);
	float glow_mask = exp(-outer_d / max(glow_spread, 0.1)) * step(-0.5, d);
	// Fade glow smoothly to 0 before the quad edge so it never clips
	float edge_fade = 1.0 - smoothstep(pad * 0.55, pad, outer_d);
	float glow_a = glow_col.a * glow_mask * edge_fade;

	// Composite: outer glow -> interior fill -> crisp neon border on top
	vec4 out_col = vec4(glow_col.rgb, glow_a);
	float fa = fill.a * inside_mask;
	out_col.rgb = mix(out_col.rgb, fill_rgb, fa);
	out_col.a = max(out_col.a, fa);

	float ba = border_col.a * border_mask;
	out_col.rgb = mix(out_col.rgb, border_col.rgb, ba);
	out_col.a = max(out_col.a, ba);

	COLOR = out_col;
}
