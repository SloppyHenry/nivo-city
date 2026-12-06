// Car ground light: light cone and tail light spot as one MultiMesh plane per
// car, two instances. INSTANCE_CUSTOM: r = energy, g = mode (0 cone,
// 1 spot), b = opacity. Instance color = light color.
// Cone: trapezoid, 0.2 of the mesh width at the car and 0.5 at the end, falling off forwards.
// Spot: radial falloff as in ground_glow.gdshader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

varying float energy;
varying float mode;
varying float opacity;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	energy = INSTANCE_CUSTOM.r;
	mode = INSTANCE_CUSTOM.g;
	opacity = INSTANCE_CUSTOM.b;
}

void fragment() {
	float t = UV.y;
	float mask = 1.0;
	float fade = 1.0;
	if (mode < 0.5) {
		// Cone: the width is 0.2 of the mesh width at the back and 0.5 at the front.
		float half_w = mix(0.2, 0.5, t);
		mask = clamp((half_w - abs(UV.x - 0.5)) * 8.0, 0.0, 1.0);
		// The falloff is linear, otherwise the cone is gone after 4 m.
		fade = 1.0 - t;
	} else {
		// Spot: same falloff as the street lamp spot.
		float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
		fade = clamp(1.0 - 1.3 * d, 0.0, 1.0);
	}
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * mask * opacity * energy;
}
