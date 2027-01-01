shader_type spatial;
render_mode unshaded, shadows_disabled;
// LED wall: two pictures of three layers (ground, pattern, figure) fading into each other. The
// layers move as screen.rs computes; the dots of the wall show only from close by.

uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D pattern : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D figure : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D ground_before : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D pattern_before : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D figure_before : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;

// A film lies in the ground sampler: 4 by 8 frames of 3:1.
uniform bool film = false;
uniform bool film_before = false;
uniform float frame = 0.0;
uniform float fade = 1.0;
uniform float drift = 0.0;
// Turn in turns and height of the figure (x, y), the picture before in z, w.
uniform vec4 figure_way = vec4(0.0);
uniform float figure_size = 1.0;
uniform float bright = 0.0;
uniform float energy = 1.15;
// Width by height of the picture, and lights across the wall.
uniform float aspect = 3.0;
uniform float dots = 240.0;

vec2 figure_uv(vec2 uv, vec2 way) {
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	float a = way.x * TAU;
	p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p / figure_size;
	return p / vec2(aspect, 1.0) + vec2(0.5, 0.5 + way.y);
}

vec3 over(vec3 below, vec4 above, float part) {
	return mix(below, above.rgb, above.a * part);
}

float inside(vec2 uv) {
	vec2 d = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return d.x * d.y;
}

// The frame shown now, cut to the shape of the wall.
vec3 movie(sampler2D atlas, vec2 uv, vec2 dx, vec2 dy) {
	vec2 part = vec2(min(aspect / 3.0, 1.0), min(3.0 / aspect, 1.0));
	vec2 p = clamp((uv - 0.5) * part + 0.5, vec2(0.002), vec2(0.998));
	vec2 cell = vec2(mod(frame, 4.0), floor(frame / 4.0));
	vec2 grid = vec2(4.0, 8.0);
	return textureGrad(atlas, (cell + p) / grid, dx * part / grid, dy * part / grid).rgb;
}

void fragment() {
	vec2 slide = vec2(drift, 0.0);
	// The slide jumps back by one width once a round: gradients from the plain UV.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 f = figure_uv(UV, figure_way.xy);
	vec3 now = texture(ground, UV).rgb;
	now = over(now, textureGrad(pattern, UV + slide, dx, dy), 1.0);
	now = over(now, texture(figure, f), inside(f));
	if (film) {
		now = movie(ground, UV, dx, dy);
	}
	vec2 g = figure_uv(UV, figure_way.zw);
	vec3 old = texture(ground_before, UV).rgb;
	old = over(old, textureGrad(pattern_before, UV + slide, dx, dy), 1.0);
	old = over(old, texture(figure_before, g), inside(g));
	if (film_before) {
		old = movie(ground_before, UV, dx, dy);
	}
	vec2 cell = UV * vec2(dots, dots / aspect);
	float near = clamp(1.0 - 2.5 * max(fwidth(cell.x), fwidth(cell.y)), 0.0, 1.0);
	float dot_light = 1.0 - smoothstep(0.32, 0.55, length(fract(cell) - 0.5));
	ALBEDO = mix(old, now, fade) * bright * energy * mix(1.0, 0.35 + 1.1 * dot_light, near);
}
