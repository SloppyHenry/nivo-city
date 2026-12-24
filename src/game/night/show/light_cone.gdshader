shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Beam of a lamp in the haze: a cylinder along +y, narrowed to the lens at its start.
// Instance color = light, alpha = brightness; custom x = radius at the lens / at the end.

uniform float strength = 0.75;

varying vec3 outward;
varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
	float wide = mix(INSTANCE_CUSTOM.x, 1.0, along);
	outward = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z)
			+ vec3(0.0, 0.0, 1e-5));
	VERTEX = vec3(VERTEX.x * wide, along, VERTEX.z * wide);
}

void fragment() {
	// Thick in the middle, soft at the rim.
	float facing = abs(dot(normalize(outward), VIEW));
	float body = pow(facing, 2.2);
	float fade = pow(1.0 - along, 1.3) + 0.05 * (1.0 - along);
	// No white wall in front of the eyes when the camera stands in the beam.
	float near = smoothstep(0.4, 3.0, -VERTEX.z);
	ALBEDO = COLOR.rgb * (COLOR.a * strength * body * fade * near);
}
