shader_type spatial;
render_mode cull_disabled;
// All plain surfaces of a piece of furniture in one (InteriorPiece). COLOR: colour as stored
// in the model (sRGB), a = strength of its glow / energy_scale; UV: roughness and metal.

uniform float energy_scale = 4.0;
// Neon in rooms: strong enough to glow without turning the room white.
uniform float glow_max = 1.1;

varying flat float v_glow;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	v_glow = min(COLOR.a * energy_scale, glow_max);
}

void fragment() {
	vec3 tone = to_linear(COLOR.rgb);
	ALBEDO = tone;
	EMISSION = tone * v_glow;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
}
