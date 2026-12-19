shader_type canvas_item;
// Subtle diegetic hologram scanline + glass sheen for floating HUD panels.

uniform float scan_strength = 0.045;
uniform float line_density = 180.0;
uniform float sheen_strength = 0.06;
uniform vec4 tint : source_color = vec4(0.13, 0.90, 1.0, 1.0);

void fragment() {
	float scan = sin(UV.y * line_density * 3.14159) * 0.5 + 0.5;
	float top_glow = exp(-UV.y * 4.5) * sheen_strength;
	float edge = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);
	float alpha = (scan * scan_strength + top_glow) * (0.4 + 0.6 * edge);
	COLOR = vec4(tint.rgb, alpha);
}
