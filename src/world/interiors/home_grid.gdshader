shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Wall-aligned interior floor grid: 1.0 m major tiles, 0.5 m half-tiles, subtle 0.25 m snap lines.

uniform vec3 grid_color : source_color = vec3(0.13, 0.9, 1.0);
uniform vec2 room_size = vec2(5.0, 7.0);
uniform float alpha_scale = 0.52;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

float line(float v, float step_m) {
	float f = abs(fract(v / step_m + 0.5) - 0.5) * step_m;
	float w = max(fwidth(v), 0.002);
	return 1.0 - smoothstep(0.0, w * 1.35, f);
}

void fragment() {
	vec2 p = lpos.xz + room_size * 0.5;
	float major = max(line(p.x, 1.0), line(p.y, 1.0));
	float half_g = max(line(p.x, 0.5), line(p.y, 0.5)) * 0.42;
	float fine = max(line(p.x, 0.25), line(p.y, 0.25)) * 0.16;
	float g = max(major, max(half_g, fine));
	ALBEDO = grid_color;
	ALPHA = g * alpha_scale;
}
