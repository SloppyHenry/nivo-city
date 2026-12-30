// Letters of the shop signs (ShopSigns): a unit square per letter. INSTANCE_CUSTOM = place in the
// atlas (0..1): x, y, width, height. Instance color = tube; the middle of a stroke burns cream.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 core : source_color = vec4(1.0, 0.93, 0.8, 1.0);
uniform float energy = 1.5;

varying flat vec4 place;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	place = INSTANCE_CUSTOM;
}

void fragment() {
	float ink = texture(atlas, place.xy + UV * place.zw).r;
	if (ink < 0.4) {
		discard;
	}
	ALBEDO = mix(srgb_to_linear(COLOR.rgb), core.rgb, 0.4 * smoothstep(0.7, 1.0, ink)) * energy;
}
