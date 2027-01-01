shader_type canvas_item;
render_mode unshaded, blend_disabled;
// One fixed step of the wave field ([WaveField]): a damped wave equation on a height field.
// In: last state (r = height, g = height one step before, b = foam). Out: the next state.
// The field moves in whole texels (`shift`), the current carries it along (`drift`, texels per
// step). Mask texels that are not water reflect the waves (the neighbour takes the own height).

#include "res://src/world/terrain/water/waves/water_chop.gdshaderinc"

uniform sampler2D state : filter_linear, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
// mask uv = field uv * zw + xy
uniform vec4 mask_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 shift = vec2(0.0);
uniform vec2 drift = vec2(0.0);
uniform float texels = 256.0;
// c² of the wave equation (≤ 0.5 stays stable) and loss per step.
uniform float speed = 0.45;
uniform float damping = 0.985;
// Smoothing of the velocity (biharmonic: only the finest ripples) and breaking: from x m the
// loss grows softly, at y m a step keeps 1 - z ([WaveField] SMOOTH, BREAK_*).
uniform float ripple_smooth = 0.003;
uniform vec3 break_at = vec3(0.8, 1.5, 0.3);
// About 1 s of foam at 30 steps per second.
uniform float foam_fade = 0.9;
uniform vec4 drops[24];
// Hulls of boats: pairs of (centre uv, half length, half width in uv) and (heading x, z, facing
// x, z). Their water is held still and reflects like a wall. The hole in the surface is cut
// where the boat is drawn (field_held in water_waves.gdshaderinc).
uniform vec4 hulls[8];
uniform int hull_count = 0;
uniform int drop_count = 0;
// The wind's waves (not in the state): field corner x, z, size in m, clock; wind, < 0 = none.
uniform vec4 chop_area = vec4(0.0, 0.0, 32.0, 0.0);
uniform float chop_wind = -1.0;

const float EDGE_FADE = 0.06;
// Share of the wind's waves a wall throws back (the field's damping makes them a little
// higher), and what a wall takes off the speed of the water beside it: nothing builds up
// between two quays (same numbers in tests/helpers/wave_reference.gd).
const float THROWN = 0.8;
const float SWALLOWED = 0.3;

// 1 inside a hull, soft over about one texel at its side.
float hull_in(vec2 uv, float px) {
	float inside = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i >= hull_count) {
			break;
		}
		vec4 c = hulls[i * 2];
		vec2 d = hulls[i * 2 + 1].xy;
		vec2 o = uv - c.xy;
		// Rounded ends: a capsule along the heading.
		float a = clamp(dot(o, d), -c.z + c.w, c.z - c.w);
		float r = length(o - d * a);
		inside = max(inside, 1.0 - smoothstep(c.w - px, c.w + px, r));
	}
	return inside;
}

bool wet(vec2 uv) {
	return texture(mask, uv * mask_rect.zw + mask_rect.xy).r > 0.5
		&& hull_in(uv, 0.0) < 0.5;
}

vec4 at(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(state, uv);
}

// The neighbours below take `uv` in the NEW field (where mask and hulls are given) and read
// the last state `back` further on, in the old field (shift and drift). Testing water at the
// state's place instead made every wall shake while the field moved.
// A wall stops the wind's waves as well: what they would rise towards it the field takes off,
// so they run back from it, bend around it and leave the water behind it calm.
float wind_wave(vec2 uv) {
	return chop_height(chop_area.xy + uv * chop_area.z, chop_area.w, chop_wind,
		chop_speed(chop_area.z / texels));
}

float side(vec2 uv, vec2 back, float own, float wind_own, inout float wall) {
	if (wet(uv)) {
		return at(uv + back).r;
	}
	wall = 1.0;
	return chop_wind < 0.0 ? own : own + (wind_own - wind_wave(uv)) * THROWN;
}

// Change since the last step at uv; a dry neighbour mirrors `own`.
float q_at(vec2 uv, vec2 back, float own) {
	if (!wet(uv)) {
		return own;
	}
	vec4 s = at(uv + back);
	return s.r - s.g;
}

float lap_q(vec2 uv, vec2 back, vec2 px) {
	float c = q_at(uv, back, 0.0);
	return q_at(uv + vec2(px.x, 0.0), back, c) + q_at(uv - vec2(px.x, 0.0), back, c)
		+ q_at(uv + vec2(0.0, px.y), back, c) + q_at(uv - vec2(0.0, px.y), back, c) - 4.0 * c;
}

// Laplace of the Laplace of the change; a dry neighbour mirrors the own Laplace.
float bilap_q(vec2 uv, vec2 back, vec2 px) {
	float c = lap_q(uv, back, px);
	float sum = 0.0;
	vec2 o[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		sum += wet(uv + o[i]) ? lap_q(uv + o[i], back, px) : c;
	}
	return sum - 4.0 * c;
}

void fragment() {
	vec2 px = vec2(1.0 / texels);
	vec2 back = (shift - drift) * px;
	vec2 src = UV + back;
	if (!wet(UV)) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec4 s = at(src);
		float h = s.r;
		float wind_h = chop_wind < 0.0 ? 0.0 : wind_wave(UV);
		float wall = 0.0;
		float sum = side(UV + vec2(px.x, 0.0), back, h, wind_h, wall)
			+ side(UV - vec2(px.x, 0.0), back, h, wind_h, wall)
			+ side(UV + vec2(0.0, px.y), back, h, wind_h, wall)
			+ side(UV - vec2(0.0, px.y), back, h, wind_h, wall);
		float next = 2.0 * h - s.g + speed * (sum - 4.0 * h)
			- ripple_smooth * bilap_q(UV, back, px);
		if (chop_wind >= 0.0) {
			next -= SWALLOWED * wall * (h - s.g);
		}
		next *= damping * (1.0 - break_at.z * smoothstep(break_at.x, break_at.y, abs(h)));
		float foam = s.b * foam_fade;
		for (int i = 0; i < 24; i++) {
			if (i >= drop_count) {
				break;
			}
			vec4 d = drops[i];
			vec2 off = (UV - d.xy) / max(abs(d.z), px.x);
			float g = exp(-dot(off, off) * 2.0);
			// The steady push of a body (radius > 0) fades where it would lift or sink the water
			// further than it already stands; bursts (radius < 0) always count.
			float with_h = (d.z > 0.0 && -d.w * h > 0.0) ? 1.0 - smoothstep(0.3, 0.7, abs(h)) : 1.0;
			next -= d.w * g * with_h;
			// Only real splashes foam (bursts, not the steady push of a body).
			foam = max(foam, clamp((abs(d.w) - 0.04) * 10.0, 0.0, 1.0) * g);
		}
		// A crest that meets a wall, a shore or a hull leaves foam (the mask is soft near them).
		if (chop_wind >= 0.0) {
			float near = 1.0 - smoothstep(0.7, 0.98, texture(mask, UV * mask_rect.zw + mask_rect.xy).r);
			near = max(near, smoothstep(0.02, 0.5, hull_in(UV, px.x * 4.0)));
			float crest = (next + wind_h) / chop_top(chop_wind);
			foam = max(foam, near * smoothstep(0.5, 1.2, crest) * mix(0.45, 0.95, chop_wind));
		}
		// Waves fade out towards the edge of the field instead of bouncing off it.
		vec2 e = min(UV, 1.0 - UV);
		float edge = smoothstep(0.0, EDGE_FADE, min(e.x, e.y));
		float held = 1.0 - hull_in(UV, px.x);
		COLOR = vec4(clamp(next * edge * held, -4.0, 4.0), h * edge * held, foam, 1.0);
	}
}
