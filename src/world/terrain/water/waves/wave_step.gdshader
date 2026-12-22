shader_type canvas_item;
render_mode unshaded, blend_disabled;
// One fixed step of the wave field ([WaveField]): a damped wave equation on a height field.
// In: last state (r = height, g = height one step before, b = foam). Out: the next state.
// The field moves in whole texels (`shift`), the current carries it along (`drift`, texels per
// step). Mask texels that are not water reflect the waves (the neighbour takes the own height).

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
// About 1 s of foam at 30 steps per second.
uniform float foam_fade = 0.9;
uniform vec4 drops[16];
uniform int drop_count = 0;

const float EDGE_FADE = 0.06;

bool wet(vec2 uv) {
	return texture(mask, uv * mask_rect.zw + mask_rect.xy).r > 0.5;
}

vec4 at(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(state, uv);
}

float side(vec2 uv, float own) {
	return wet(uv) ? at(uv).r : own;
}

void fragment() {
	vec2 px = vec2(1.0 / texels);
	vec2 src = UV + (shift - drift) * px;
	if (!wet(UV)) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec4 s = at(src);
		float h = s.r;
		float sum = side(src + vec2(px.x, 0.0), h) + side(src - vec2(px.x, 0.0), h)
			+ side(src + vec2(0.0, px.y), h) + side(src - vec2(0.0, px.y), h);
		float next = (2.0 * h - s.g + speed * (sum - 4.0 * h)) * damping;
		float foam = s.b * foam_fade;
		for (int i = 0; i < 16; i++) {
			if (i >= drop_count) {
				break;
			}
			vec4 d = drops[i];
			vec2 off = (UV - d.xy) / max(d.z, px.x);
			float g = exp(-dot(off, off) * 2.0);
			next -= d.w * g;
			// Only real splashes foam (bursts, not the steady push of a body).
			foam = max(foam, clamp((abs(d.w) - 0.04) * 10.0, 0.0, 1.0) * g);
		}
		// Waves fade out towards the edge of the field instead of bouncing off it.
		vec2 e = min(UV, 1.0 - UV);
		float edge = smoothstep(0.0, EDGE_FADE, min(e.x, e.y));
		COLOR = vec4(clamp(next * edge, -4.0, 4.0), h * edge, foam, 1.0);
	}
}
