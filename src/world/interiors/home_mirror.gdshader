shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// The mirrored camera's picture; it is mirrored horizontally like a real mirror.
uniform sampler2D view : source_color, filter_nearest;
// Dull glass: a touch of the frame color and darker edges.
uniform vec4 tint : source_color;

void fragment() {
	vec3 c = texture(view, vec2(1.0 - UV.x, UV.y)).rgb;
	vec2 e = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.75, 1.0, max(e.x, e.y));
	ALBEDO = mix(c * 0.92, tint.rgb * 0.4, 0.06 + edge * 0.35);
}
