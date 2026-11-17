// Nachthimmel: heller Streifen am Horizont, darüber Nachtblau, Pixel-Sterne, Mondscheibe.
shader_type sky;

uniform vec4 sky_color : source_color;
uniform vec4 horizon_color : source_color;
// Höhe (Richtung, 0..1), bis zu der der helle Horizontstreifen ausläuft.
uniform float horizon_width = 0.12;
uniform vec4 star_color : source_color;
uniform vec4 moon_color : source_color;
uniform vec3 moon_direction = vec3(-0.53, 0.42, -0.71);
uniform float moon_size = 0.05;
uniform float moon_energy = 1.4;
uniform float moon_halo = 0.22;
uniform float moon_halo_energy = 0.35;
uniform float star_cells = 220.0;
uniform float star_threshold = 0.9965;
uniform float star_min_height = 0.08;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float height = clamp(dir.y, 0.0, 1.0);
	// Der Streifen nur über dem Horizont und nur im sichtbaren Himmel: in den
	// Spiegelungen (Wasser, Fassaden) und unter dem Horizont bleibt es Nachtblau.
	float band = 1.0 - smoothstep(0.0, horizon_width, height);
	band *= smoothstep(-0.02, 0.0, dir.y);
	if (AT_CUBEMAP_PASS) {
		band = 0.0;
	}
	vec3 col = mix(sky_color.rgb, horizon_color.rgb, band);
	float star = hash(floor(dir * star_cells));
	if (dir.y > star_min_height && star > star_threshold) {
		col = mix(col, star_color.rgb, (star - star_threshold) / (1.0 - star_threshold));
	}
	float moon_d = distance(dir, normalize(moon_direction));
	if (moon_d < moon_size) {
		col = moon_color.rgb * moon_energy;
	} else {
		// Der Hof fällt vom Rand der Scheibe auf null bei moon_halo Richtung.
		float ring = clamp((moon_d - moon_size) / moon_halo, 0.0, 1.0);
		col += moon_color.rgb * moon_halo_energy * (1.0 - ring) * (1.0 - ring);
	}
	COLOR = col;
}
