// Nachthimmel: Verlauf vom Horizont (Nebelfarbe) nach oben, Pixel-Sterne, Mondscheibe.
shader_type sky;

uniform vec4 sky_color : source_color;
uniform vec4 horizon_color : source_color;
uniform vec4 star_color : source_color;
uniform vec4 moon_color : source_color;
uniform vec3 moon_direction = vec3(-0.53, 0.42, -0.71);
uniform float moon_size = 0.03;
uniform float moon_energy = 1.4;
uniform float star_cells = 220.0;
uniform float star_threshold = 0.9965;
uniform float star_min_height = 0.08;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float height = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_color.rgb, sky_color.rgb, sqrt(height));
	float star = hash(floor(dir * star_cells));
	if (dir.y > star_min_height && star > star_threshold) {
		col = mix(col, star_color.rgb, (star - star_threshold) / (1.0 - star_threshold));
	}
	if (distance(dir, normalize(moon_direction)) < moon_size) {
		col = moon_color.rgb * moon_energy;
	}
	COLOR = col;
}
