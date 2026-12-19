shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Editor views over the terrain ([ViewsLayer]): lies on the grid mesh of the ground
// overlay and lifts it by the same height texture. One cell raster [data] per view.
// mode: 1 contours (+ water line from the wet mask), 2 slope stages, 3 water flow,
// 4 quarters, 0 nothing (street views draw lines of their own).

uniform int mode = 0;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 field_rect = vec4(0.0); // x0, z0, width, depth (0 = flat)
uniform sampler2D data : filter_nearest, repeat_disable;
uniform sampler2D data_smooth : filter_linear, repeat_disable;
uniform vec4 data_rect = vec4(0.0, 0.0, 1.0, 1.0); // world rect of the raster
uniform float lift = 0.05;
uniform float alpha = 0.45;
uniform vec4 steps[4];
uniform vec4 extra[4]; // contours: minor, major, water line · flow: low, high, sink
uniform vec4 quarters[16];
uniform float minor_step = 5.0;
uniform float major_step = 25.0;
// Depressions shallower than this share of the flow scale are not marked (flat towns).
uniform float sink_min = 0.08;

varying vec3 wpos;
varying float hgt;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hgt = 0.0;
	if (field_rect.z > 0.0) {
		hgt = textureLod(heights, (wpos.xz - field_rect.xy) / field_rect.zw, 0.0).r;
	}
	VERTEX.y += hgt + lift;
	wpos.y += hgt + lift;
}

float iso(float v, float step_m, float width) {
	float f = abs(fract(v / step_m - 0.5) - 0.5) * step_m;
	float w = max(fwidth(v), 0.0001);
	return 1.0 - smoothstep(w * width * 0.5, w * width, f);
}

vec4 contours(vec2 uv) {
	float dense = fwidth(hgt);
	float minor = iso(hgt, minor_step, 1.6) * (1.0 - smoothstep(1.0, 2.5, dense));
	float major = iso(hgt, major_step, 3.0) * (1.0 - smoothstep(6.0, 12.0, dense) * 0.6);
	float wet = texture(data_smooth, uv).r;
	float shore = 1.0 - smoothstep(0.0, max(fwidth(wet), 0.0001) * 2.0, abs(wet - 0.5));
	vec4 c = vec4(extra[0].rgb, minor * 0.55);
	c = mix(c, vec4(extra[1].rgb, 0.9), major);
	return mix(c, vec4(extra[2].rgb, 1.0), shore);
}

// Arrow in a cell: f = position in the cell (0…1), d = direction, px = cell size in pixels.
float arrow(vec2 f, vec2 d, float px) {
	vec2 p = f - 0.5;
	vec2 a = -d * 0.32;
	vec2 b = d * 0.32;
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	float line = length(p - (a + ab * t));
	vec2 side = vec2(-d.y, d.x);
	float head = min(length(p - (b - d * 0.14 + side * 0.12)), length(p - (b - d * 0.14 - side * 0.12)));
	float w = 1.2 / max(px, 0.001);
	return (1.0 - smoothstep(w, w * 2.0, line)) + (1.0 - smoothstep(w * 1.5, w * 3.0, head)) * 0.8;
}

vec4 flow(vec2 uv, vec2 tc) {
	vec4 v = texture(data, uv);
	if (v.a > 0.5) {
		return vec4(0.0);
	}
	float amount = v.r;
	vec4 c = vec4(mix(extra[0].rgb, extra[1].rgb, pow(amount, 1.6)), 0.12 + amount * 0.75);
	if (v.b >= sink_min) {
		c = vec4(extra[2].rgb * (0.6 + v.b * 0.6), 0.45 + v.b * 0.4);
	}
	int dir = int(round(v.g * 255.0));
	float px = 1.0 / max(fwidth(tc.x), 0.0001);
	if (dir > 0 && px > 14.0) {
		float ang = float(dir - 1) * 0.7853982;
		float a = clamp(arrow(fract(tc), vec2(cos(ang), sin(ang)), px), 0.0, 1.0);
		a *= smoothstep(14.0, 24.0, px);
		c = mix(c, vec4(extra[1].rgb, 0.9), a * 0.8);
	}
	return c;
}

int id_at(vec2 tc, vec2 size) {
	return int(round(texture(data, (floor(tc) + 0.5) / size).r * 255.0));
}

vec4 quarter(vec2 tc, vec2 size) {
	int id = id_at(tc, size);
	vec2 f = fract(tc);
	float bw = clamp(fwidth(tc.x) * 1.5, 0.06, 0.5);
	bool edge = (f.x < bw && id_at(tc - vec2(1.0, 0.0), size) != id)
		|| (f.x > 1.0 - bw && id_at(tc + vec2(1.0, 0.0), size) != id)
		|| (f.y < bw && id_at(tc - vec2(0.0, 1.0), size) != id)
		|| (f.y > 1.0 - bw && id_at(tc + vec2(0.0, 1.0), size) != id);
	if (id == 0) {
		return edge ? vec4(extra[0].rgb, 0.5) : vec4(0.0);
	}
	vec3 c = quarters[(id - 1) % 16].rgb;
	return edge ? vec4(mix(c, vec3(1.0), 0.35), 0.95) : vec4(c, alpha * 0.45);
}

void fragment() {
	vec2 uv = (wpos.xz - data_rect.xy) / data_rect.zw;
	vec2 size = vec2(textureSize(data, 0));
	vec2 tc = uv * size;
	vec4 c = vec4(0.0);
	if (mode == 1) {
		c = contours(uv);
	} else if (mode == 2) {
		int s = clamp(int(round(texture(data, uv).r * 255.0)), 0, 3);
		c = vec4(steps[s].rgb, alpha * (0.55 + float(s) * 0.15));
	} else if (mode == 3) {
		c = flow(uv, tc);
	} else if (mode == 4) {
		c = quarter(tc, size);
	}
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		c.a = 0.0;
	}
	ALBEDO = c.rgb * 0.9;
	ALPHA = c.a;
}
