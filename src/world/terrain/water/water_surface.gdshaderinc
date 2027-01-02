// Calm night water, shared by water_simple.gdshader and water_full.gdshader (WATER_FULL).
// Lit surface: two opposing wave normals (rivers: along UV.y with the flow), low roughness and
// Fresnel, dark towards the middle, see-through at the edge. The depth comes from the depth
// texture, so the edge is soft at walls and pillars too. It is therefore drawn with the
// see-through things, where the engine has no screen space reflections: WATER_FULL traces its
// own. COLOR: r = depth 0..1, g = gradient 0..1, b = 1 river, a = half width / 64 m (rivers).

#include "res://src/world/terrain/water/waves/water_waves.gdshaderinc"
#include "res://src/world/terrain/water/waves/water_chop.gdshaderinc"
#include "res://src/world/terrain/water/sea_cells.gdshaderinc"

// z = wind ([WeatherView]).
global uniform vec4 weather;

uniform vec3 deep_color : source_color;
uniform vec3 shallow_color : source_color;
uniform vec3 foam_color : source_color;
// Cool shimmer of the night sky, it carries the wave pattern where nothing is mirrored.
uniform vec3 sky_color : source_color;
uniform float sky_glow = 0.055;
// Pictures of the surroundings (CityMirror): north, east, south, west, taken at mirror_at.
uniform sampler2D mirror_0 : filter_linear, repeat_disable;
uniform sampler2D mirror_1 : filter_linear, repeat_disable;
uniform sampler2D mirror_2 : filter_linear, repeat_disable;
uniform sampler2D mirror_3 : filter_linear, repeat_disable;
uniform vec3 mirror_at;
uniform float mirror_on = 0.0;
// false: flat city water without a bed below it, the depth comes from COLOR alone.
uniform bool has_bed = true;
uniform float wave_strength = 0.16;
uniform float body_glow = 0.8;
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

const float HALF_WIDTH = 64.0;
// Water depth in m at which the bed is out of sight / the edge has faded in.
#ifndef WATER_CLEAR_M
#define WATER_CLEAR_M 1.3
#endif
const float CLEAR = WATER_CLEAR_M;
const float EDGE = 0.22;
// Distance in m over which the waves fade into a rougher, still surface.
const vec2 CALM = vec2(25.0, 260.0);
const float PHASE = 6.0;
// Distance in m at which the pictured surroundings are taken to stand.
const float AROUND = 200.0;
// CityMirror.LIFT
const float LIFT = 0.7;
// Below this share of mirrored light nothing is looked up.
const float FAINT = 0.03;

varying vec3 world;
varying vec3 across;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = COLOR.b > 0.5 ? TANGENT : vec3(1.0, 0.0, 0.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

vec2 wave(vec2 p) {
	return texture(waves, p).xy * 2.0 - 1.0;
}

// Slope of the surface (x across, y along) at p in m; `run` = way of the current in m/s, `wind`
// 0..1. Four sizes turned against each other by odd angles never repeat together; gusts make
// some patches rougher and others smooth.
vec2 slopes(vec2 p, float run, float wind) {
	const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	const mat2 LEAN = mat2(vec2(0.938, -0.346), vec2(0.346, 0.938));
	vec2 blow = run > 0.0 ? vec2(0.0) : chop_dir(0.0) * (0.12 + 0.6 * wind) * TIME;
	vec2 down = vec2(0.0, run * TIME) + blow;
	vec2 wide = wave((p.yx - down.yx * 0.8) / 31.0 + 0.71);
	vec2 mid = wave((LEAN * (p - down * 0.9)) / 13.7 + wide * 0.05 + 0.19);
	float gust = smoothstep(-0.45, 0.45, wide.x + 0.6 * mid.y);
	vec2 s = wave((p - down) / 9.0) * mix(0.3, 0.6, gust);
	s += wave((TURN * p + vec2(0.13, 0.11) * TIME - TURN * down * 0.55) / 4.3 + 0.37) * mix(0.3, 0.55, gust);
	return (s + wide * 0.3 + mid * 0.25) * (1.0 + 0.6 * wind);
}

// Rapids: extra ripples whose speed follows the gradient. Two phases, so that a speed that
// changes along the river never shears the pattern.
vec2 rapids(vec2 p, float grade) {
	float t = fract(TIME / PHASE);
	float u = fract(t + 0.5);
	vec2 a = wave((p - vec2(0.0, t * PHASE * grade * 5.0)) / 5.0);
	vec2 b = wave((p - vec2(0.0, u * PHASE * grade * 5.0)) / 5.0 + 0.5);
	return mix(a, b, abs(t * 2.0 - 1.0));
}

vec3 view_at(vec2 uv, mat4 inv_projection) {
	vec4 v = inv_projection * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return v.xyz / v.w;
}

vec4 mirror_tap(int side, vec2 uv) {
	if (side == 0) {
		return textureLod(mirror_0, uv, 0.0);
	}
	if (side == 1) {
		return textureLod(mirror_1, uv, 0.0);
	}
	if (side == 2) {
		return textureLod(mirror_2, uv, 0.0);
	}
	return textureLod(mirror_3, uv, 0.0);
}

// Surroundings seen from `from` along `dir` (world space), drawn out vertically like lights on
// moving water; a = 0 where there is only sky.
vec4 surroundings(vec3 from, vec3 dir) {
	vec3 off = from - mirror_at;
	off.xz *= min(1.0, AROUND * 0.8 / max(length(off.xz), 0.001));
	float a = max(dot(dir.xz, dir.xz), 0.0001);
	float b = dot(off.xz, dir.xz);
	float c = dot(off.xz, off.xz) - AROUND * AROUND;
	vec3 h = off + dir * ((-b + sqrt(b * b - a * c)) / a);
	bool ns = abs(h.z) > abs(h.x);
	int side = ns ? (h.z < 0.0 ? 0 : 2) : (h.x > 0.0 ? 1 : 3);
	float far = ns ? abs(h.z) : abs(h.x);
	float right = side == 0 ? h.x : (side == 1 ? h.z : (side == 2 ? -h.x : -h.z));
	float slope = h.y / far;
	vec2 uv = vec2(right / far, LIFT - slope) * 0.5 + 0.5;
	vec4 col = mirror_tap(side, uv) * 0.4;
	col += mirror_tap(side, uv + vec2(0.0, 0.018)) * 0.3;
	col += mirror_tap(side, uv - vec2(0.0, 0.018)) * 0.3;
	return col * mirror_on * (1.0 - smoothstep(LIFT + 0.6, LIFT + 0.95, slope));
}

// Only the depth (view space z) of the picture at uv, cheaper than view_at.
float depth_at(vec2 uv, mat4 inv_projection) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	return inv_projection[3].z / (inv_projection[2].w * d + inv_projection[3].w);
}
