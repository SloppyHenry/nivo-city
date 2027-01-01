// Additive light spot on the ground under street lamps (MultiMesh on a plane).
// Instance color = light color; runs out softly, without a rim.
// The quad floats a little above the street, so it lights only what lies level behind it:
// added to everything below it, shoes and tyres took the colour of the pavement and looked sunk.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float opacity = 0.3;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	float fade = (1.0 - d * d) * (1.0 - d * d) * (1.0 - 0.45 * d);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 behind = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	float level = smoothstep(0.5, 0.8, abs(normalize(cross(dFdx(behind), dFdy(behind))).y));
	ALBEDO = srgb_to_linear(COLOR.rgb) * fade * opacity * level;
}
