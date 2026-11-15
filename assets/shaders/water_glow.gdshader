// Leuchtendes Wasser: Grundfarbe x Energie, dazu wandernde Glanzlinien.
// Die Glanzlinien wandern mit der Weltposition, darum gleich bei allen
// Instanzen. speed und scale bestimmen das Muster, strength die Hellheit.
shader_type spatial;
render_mode unshaded;

uniform float energy = 1.0;
uniform float spark_speed = 0.35;
uniform float spark_scale = 0.12;
uniform float spark_strength = 0.45;
uniform vec4 spark_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 world;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(vertex_position, 1.0)).xyz;
}

void fragment() {
	float lines = sin(world.x * spark_scale + TIME * spark_speed)
		+ cos(world.z * spark_scale * 1.7 - TIME * spark_speed * 0.8);
	float spark = max(0.0, lines - 0.5) * spark_strength;
	vec3 base = srgb_to_linear(COLOR.rgb) * energy;
	ALBEDO = base + srgb_to_linear(spark_color.rgb) * spark;
}
