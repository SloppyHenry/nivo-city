// Car tail light spot: one MultiMesh plane per car behind it.
// INSTANCE_CUSTOM: r = energy, b = opacity. Instance color = light color.
// Radial falloff as in ground_glow.gdshader. The low beam is a light volume
// (vehicle_beam_volume.gdshader).
shader_type spatial;
// fog_disabled: fog on an additive plane would show the whole plane as a box.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// 0 = straight falloff with a visible rim, 1 = runs out softly.
uniform float soft = 0.0;

varying float energy;
varying float opacity;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	energy = INSTANCE_CUSTOM.r;
	opacity = INSTANCE_CUSTOM.b;
}

void fragment() {
	float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	float round_edge = (1.0 - d * d) * (1.0 - d * d) * (1.0 - 0.45 * d);
	float fade = mix(clamp(1.0 - 1.3 * d, 0.0, 1.0), round_edge, soft);
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * opacity * energy;
}
