shader_type spatial;
render_mode cull_disabled;
// All plain surfaces of a piece of furniture in one (InteriorPiece). COLOR: colour as stored
// in the model (sRGB), a = strength of its glow / energy_scale; UV: roughness and metal.

uniform float energy_scale = 4.0;
// Neon in rooms: strong enough to glow without turning the room white.
uniform float glow_max = 1.1;
// No power in the house: what would glow is dark glass.
uniform bool dead = false;

varying flat float v_glow;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	v_glow = min(COLOR.a * energy_scale, glow_max);
}

void fragment() {
	vec3 tone = to_linear(COLOR.rgb);
	if (dead && v_glow > 0.0) {
		tone = vec3(dot(tone, vec3(0.3, 0.6, 0.1)) * 0.08 + 0.004);
	}
	ALBEDO = tone;
	EMISSION = dead ? vec3(0.0) : tone * v_glow;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
}
