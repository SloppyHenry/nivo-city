shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Build mode ground overlay: one texture for the whole map (area colors, water),
// plus grid (16 m fine, 128 m tile) and the brush circle.

uniform sampler2D areas : filter_linear, source_color;
uniform vec4 map_rect = vec4(0.0, 0.0, 1.0, 1.0); // x0, z0, Breite, Tiefe
uniform vec3 grid_color : source_color = vec3(0.13, 0.9, 1.0);
uniform vec3 brush_color : source_color = vec3(1.0, 0.18, 0.82);
uniform vec3 brush = vec3(0.0, 0.0, 0.0); // x, z, radius (0 = off)
uniform float grid_alpha = 0.22;
uniform float area_mix = 0.0; // 0 = area colors off, 1 = districts info view
// Terrain heights (one texel per cell, centers on texel centers) and their world rect.
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 field_rect = vec4(0.0, 0.0, 0.0, 0.0); // x0, z0, width, depth (0 = flat)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (field_rect.z > 0.0) {
		float h = textureLod(heights, (wpos.xz - field_rect.xy) / field_rect.zw, 0.0).r;
		VERTEX.y += h;
		wpos.y += h;
	}
}

float line(float v, float step_m) {
	float f = abs(fract(v / step_m - 0.5) - 0.5) * step_m;
	float w = max(fwidth(v), 0.0001) * 1.0;
	return 1.0 - smoothstep(0.0, w * 1.2, f);
}

void fragment() {
	vec2 uv = (wpos.xz - map_rect.xy) / map_rect.zw;
	vec4 a = texture(areas, uv);
	a.a *= area_mix;
	float px = max(fwidth(wpos.x), fwidth(wpos.z));
	float fine = max(line(wpos.x, 16.0), line(wpos.z, 16.0)) * 0.35 * (1.0 - smoothstep(0.25, 0.8, px));
	float tile = max(line(wpos.x, 128.0), line(wpos.z, 128.0)) * (1.0 - smoothstep(2.0, 5.0, px) * 0.5);
	float g = max(fine, tile) * grid_alpha;
	float alpha = max(a.a, g);
	vec3 col = mix(a.rgb, grid_color, g / max(alpha, 0.001));
	float d = distance(wpos.xz, brush.xy);
	float ring = step(0.01, brush.z) * (1.0 - smoothstep(0.0, max(fwidth(d), 0.0001) * 1.5, abs(d - brush.z)));
	col = mix(col, brush_color, ring);
	alpha = max(alpha, ring);
	ALBEDO = col * 0.5;
	ALPHA = alpha;
}
