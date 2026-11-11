shader_type canvas_item;

uniform vec4 sky_top : source_color;
uniform vec4 sky_bottom : source_color;
uniform vec4 star_color : source_color;
uniform vec4 skyline_far : source_color;
uniform vec4 skyline_near : source_color;
uniform vec4 window_warm : source_color;
uniform vec4 window_cool : source_color;
uniform vec2 grid = vec2(640.0, 360.0);

// Zufallswert pro Pixel (stabil, kein Rauschen mit Verlauf).
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Eine Skyline-Ebene: Silhouetten mit zufällig leuchtenden Fensterpixeln.
// Rückgabe vec4(farbe, deckung) – Deckung 0 = kein Gebäude, 1 = Gebäude.
vec4 layer(vec2 px, float speed, float block_w, float min_h, float max_h,
		vec3 base, float seed) {
	float x = px.x + floor(TIME * speed);
	float block = floor(x / block_w);
	float lx = mod(x, block_w);
	float height = floor(mix(min_h, max_h, hash(vec2(block, seed))));
	float top = grid.y - height;
	if (px.y < top || lx >= block_w - 2.0) {
		return vec4(0.0);
	}
	float ly = px.y - top;
	bool window_cell = mod(lx, 3.0) == 1.0 && mod(ly, 4.0) == 2.0
			&& lx > 1.0 && lx < block_w - 3.0;
	float w_block = block * 31.0 + floor(lx / 3.0);
	float w_row = floor(ly / 4.0) + seed;
	float window_seed = hash(vec2(w_block, w_row));
	if (window_cell && window_seed > 0.7) {
		vec3 window_color = hash(vec2(block, seed + 7.0)) > 0.5
				? window_warm.rgb : window_cool.rgb;
		return vec4(window_color, 1.0);
	}
	return vec4(base, 1.0);
}

void fragment() {
	vec2 px = floor(UV * grid);
	vec3 col = mix(sky_top.rgb, sky_bottom.rgb, UV.y);
	if (px.y < grid.y * 0.6) {
		float h = hash(px);
		if (h > 0.996) {
			float tw = 0.5 + 0.5 * sin(TIME * 3.0 + h * 100.0);
			col = mix(col, star_color.rgb, tw);
		}
	}
	vec4 far = layer(px, 4.0, 22.0, 60.0, 150.0, skyline_far.rgb, 1.0);
	col = mix(col, far.rgb, far.a);
	vec4 near = layer(px, 10.0, 34.0, 30.0, 110.0, skyline_near.rgb, 2.0);
	col = mix(col, near.rgb, near.a);
	if (mod(px.y, 2.0) == 1.0) {
		col *= 0.85;
	}
	COLOR = vec4(col, 1.0);
}
