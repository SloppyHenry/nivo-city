// Night sky: bright band at the horizon, night blue above, pixel stars, moon disc.
shader_type sky;

uniform vec4 sky_color : source_color;
uniform vec4 horizon_color : source_color;
// Height (direction, 0..1) up to which the bright horizon band fades out.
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
	// The band only above the horizon and only in the visible sky: in
	// reflections (water, facades) and below the horizon it stays night blue.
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
		// The halo falls from the edge of the disc to zero at the moon_halo direction.
		float ring = clamp((moon_d - moon_size) / moon_halo, 0.0, 1.0);
		col += moon_color.rgb * moon_halo_energy * (1.0 - ring) * (1.0 - ring);
	}
	COLOR = col;
}
