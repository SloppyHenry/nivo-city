shader_type spatial;
// Plain dark haze under water: a quad right in front of the camera that darkens with the
// distance read from the depth buffer. A stand-in until the real underwater look.
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.04, 0.13, 0.2, 1.0);
// Fraction of the view lost per m and the haze right at the eye: light enough that figure and
// bed stay clear at 6 to 8 m (about half covered at 7 m).
uniform float density = 0.08;
uniform float near_haze = 0.1;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float dist = length(view.xyz / view.w);
	ALBEDO = tint.rgb;
	ALPHA = clamp(near_haze + (1.0 - near_haze) * (1.0 - exp(-dist * density)), 0.0, 0.97);
}
