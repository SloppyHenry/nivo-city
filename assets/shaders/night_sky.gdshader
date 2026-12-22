// Night sky: navy zenith, violet blue horizon, blocky voxel clouds drifting
// slowly around the city, pixel stars and a small moon disc. The clouds use
// TIME, so the (tiny, 32 px) radiance map is renewed all the time, spread over frames.
shader_type sky;

uniform vec4 sky_color : source_color;
uniform vec4 horizon_color : source_color;
// Height (direction, 0..1) up to which the horizon color fades into the zenith.
uniform float horizon_width = 0.45;
// City glow: the city lights the haze from below, a soft warm band right at
// the horizon that also brightens the undersides of low clouds a little.
uniform vec4 city_glow_color : source_color;
uniform float city_glow_height = 0.14;
uniform float city_glow_energy = 0.0;
// Weather (WeatherView): veil = cloud cover 0..1 (hides stars and moon, lets the
// cloud layer climb toward the zenith, the city lights its underside),
// flash = lightning 0..1.
uniform float veil = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(0.85, 0.85, 1.0, 1.0);
uniform vec4 cloud_color : source_color;
uniform vec4 cloud_rim_color : source_color;
// Noise value from which a block counts as cloud (higher = fewer clouds).
uniform float cloud_cover = 0.63;
// Puff size (noise frequency on the sky sphere) and block size in radians:
// square blocks of equal angle look like voxels on the screen.
uniform float cloud_frequency = 7.0;
uniform float cloud_block = 0.022;
// Elevation band (radians) of the cloud layer.
uniform float cloud_low = 0.05;
uniform float cloud_high = 0.6;
// Drift of the cloud layer around the vertical axis (radians per second).
uniform float cloud_drift = 0.004;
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

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

// Cloud density of the block (azimuth, elevation cell) a direction falls in.
float cloud_density(vec2 cell) {
	vec2 ang = (cell + 0.5) * cloud_block;
	vec3 d = vec3(cos(ang.y) * cos(ang.x), sin(ang.y), cos(ang.y) * sin(ang.x));
	vec3 p = d * cloud_frequency;
	// Flattened vertically: clouds are wider than high.
	p.y *= 1.7;
	float n = value_noise(p) * 0.62 + value_noise(p * 2.07 + 5.3) * 0.26
		+ value_noise(p * 4.3 + 11.1) * 0.12;
	float top = mix(cloud_high, 2.4, veil * veil);
	float band = smoothstep(cloud_low, cloud_low + 0.1, ang.y)
		* (1.0 - smoothstep(top - 0.2, top, ang.y));
	return n * band;
}

// Voxel clouds: x = coverage (0/1), y = top edge (empty block above),
// z = underside (empty block below).
vec3 clouds(vec3 dir, float shift) {
	vec2 ang = vec2(atan(dir.z, dir.x) + shift, asin(clamp(dir.y, -1.0, 1.0)));
	vec2 cell = floor(ang / cloud_block);
	float cover = step(cloud_cover, cloud_density(cell));
	float above = step(cloud_cover, cloud_density(cell + vec2(0.0, 1.0)));
	float below = step(cloud_cover, cloud_density(cell - vec2(0.0, 1.0)));
	return vec3(cover, cover * (1.0 - above), cover * (1.0 - below));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float height = clamp(dir.y, 0.0, 1.0);
	float band = 1.0 - smoothstep(0.0, horizon_width, height);
	vec3 col = mix(sky_color.rgb, horizon_color.rgb, band);
	float glow = 1.0 - smoothstep(-0.02, city_glow_height, dir.y);
	col += city_glow_color.rgb * city_glow_energy * glow * glow;
	vec3 cl = clouds(dir, TIME * cloud_drift);
	float star = hash(floor(dir * star_cells));
	if (cl.x < 0.5 && dir.y > star_min_height && star > star_threshold) {
		float shine = (star - star_threshold) / (1.0 - star_threshold) * (1.0 - veil);
		col = mix(col, star_color.rgb, shine);
	}
	float moon_d = distance(dir, normalize(moon_direction));
	if (moon_d < moon_size) {
		col = mix(moon_color.rgb * moon_energy, col, veil * 0.85);
	} else {
		// The halo falls from the edge of the disc to zero at the moon_halo direction.
		float ring = clamp((moon_d - moon_size) / moon_halo, 0.0, 1.0);
		col += moon_color.rgb * moon_halo_energy * (1.0 - ring) * (1.0 - ring) * (1.0 - veil * 0.7);
	}
	// Lit top edge, slightly darker underside, like the voxel puffs of the reference.
	vec3 cloud = mix(cloud_color.rgb, cloud_rim_color.rgb, cl.y);
	cloud = mix(cloud, sky_color.rgb, cl.z * 0.35);
	float low = 1.0 - smoothstep(0.0, city_glow_height * 2.5, dir.y);
	cloud += city_glow_color.rgb * city_glow_energy * 0.6 * low * cl.z;
	// Overcast: the cloud underside catches the city light.
	cloud += city_glow_color.rgb * city_glow_energy * 0.22 * veil * (1.0 - height);
	col = mix(col, cloud, cl.x);
	col += flash_color.rgb * flash * (0.35 + 0.65 * cl.x);
	COLOR = col;
}
