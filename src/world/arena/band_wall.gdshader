shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// LED wall of the concert arena. Band pictures come as four layers that lie on each other:
// ground (opaque), pattern (tiles sideways), figure, lettering. A cover or poster is the
// ground alone. Nothing flashes: all moves take seconds.

uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D pattern : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D figure : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D lettering : source_color, filter_linear_mipmap_anisotropic;
uniform bool layered = false;
// 0 = black, 1 = full picture; also fades from one band to the next.
uniform float shown = 0.0;
uniform float brightness = 1.0;
// The pattern goes once across the wall in this time (s), the figure up and down.
uniform float drift_s = 50.0;
uniform float bob_s = 5.0;
// Moves in whole pixels of the picture (steps across the wall), 0 = smooth.
uniform float pixel_steps = 0.0;

vec4 layer(sampler2D tex, vec2 uv, vec2 dx, vec2 dy) {
	vec4 c = textureGrad(tex, uv, dx, dy);
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return c * vec4(1.0, 1.0, 1.0, inside.x * inside.y);
}

float stepped(float v, float steps) {
	return steps > 0.0 ? floor(v * steps) / steps : v;
}

void fragment() {
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	// A wall that shows the picture several times has UVs beyond 1.
	vec2 uv = vec2(fract(UV.x), UV.y);
	vec3 col = textureGrad(ground, uv, dx, dy).rgb;
	if (layered) {
		vec2 at = uv + vec2(stepped(fract(TIME / drift_s), pixel_steps), 0.0);
		vec4 p = textureGrad(pattern, at, dx, dy);
		float up = sin(TIME * TAU / bob_s) * 0.02;
		vec4 f = layer(figure, uv + vec2(0.0, stepped(up, pixel_steps / 8.0)), dx, dy);
		float grow = 1.0 - 0.01 * (1.0 + sin(TIME * 0.8));
		vec4 l = layer(lettering, (uv - 0.5) * grow + 0.5, dx * grow, dy * grow);
		col = mix(col, p.rgb, p.a);
		col = mix(col, f.rgb, f.a);
		col = mix(col, l.rgb, l.a);
	}
	ALBEDO = col * brightness * shown;
}
