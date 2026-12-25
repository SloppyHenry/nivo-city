// Wet street surface (wet_ground.gdshader: sidewalk slabs, plaza paving; wet_asphalt.gdshader:
// asphalt with patches in places, ASPHALT_PATTERNS): pixel texture in
// world space, glossy everywhere and mirror-like in puddles. The puddles come
// from a soft noise in world space, so they continue across mesh borders.
// Reflections: sky radiance always, SSR when the option "ssr" is on.
#include "res://assets/shaders/weather_snow.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;

#ifdef ASPHALT_PATTERNS
// Layers of TerrainGround.PATTERNS: plain asphalt from PLAIN, asphalt with patches from PATCHED.
uniform sampler2DArray ground_patterns : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_normals : filter_nearest_mipmap_anisotropic, repeat_enable;
// Asphalt color divided by the mean color of the patterns, and their contrast.
uniform vec3 pattern_gain = vec3(0.1);
uniform vec3 pattern_mean = vec3(0.08);
uniform float pattern_contrast = 2.0;
uniform float patched_contrast = 3.0;
// Patches alone, without the speckle: how much darker or lighter and how much smoother or
// rougher they are than in the pattern, so they show in the dark and in mirrored lights.
uniform float patch_tone = 10.0;
uniform float patch_gloss = 5.0;
// Strength of the relief; more of it would break up the mirrored lights.
uniform float relief = 0.3;
// Share of the tiles with patches and cracks.
uniform float patched_share = 0.22;
// Beyond this distance (m) the relief is no longer read.
uniform float relief_to = 30.0;
const float PLAIN = 10.0;
const float PATCHED = 12.0;
// Difference to the mean that is still speckle.
const float PATCH_FROM = 0.025;
#else
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
#endif
uniform sampler2D puddle_tex : hint_default_black, filter_linear, repeat_enable;
// Size of one albedo tile and of one puddle noise tile in meters.
uniform float tile_meters = 2.3;
uniform float puddle_meters = 28.0;
// Gloss outside and inside the puddles.
uniform float wet_roughness = 0.32;
uniform float puddle_roughness = 0.14;
// Noise value from which a puddle begins and how soft its edge is.
uniform float puddle_from = 0.6;
uniform float puddle_edge = 0.16;
// Water darkens the ground below it.
uniform float puddle_darken = 0.82;
uniform float specular_amount = 0.5;
// Puddles read as mirrors only at a flat view angle (street level). From
// above they would show the dark zenith as dark blotches, so they fade out
// between these values of 1 - |cos(view angle)|.
uniform float puddle_view_from = 0.3;
uniform float puddle_view_to = 0.7;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

#ifdef ASPHALT_PATTERNS
// Asphalt color at uv (tiles); t = relief as slope along uv. A tile has patches or not and is
// turned half round at random; no patch crosses its border (tools/dev/bilder/ground_atlas.py).
// tone = patch brighter (more) or darker (less) than the mean; dark ones shine more.
vec3 asphalt(vec2 uv, float view_dist, out vec2 t, out float tone) {
	vec2 tile = floor(uv);
	float roll = fract(sin(dot(tile, vec2(12.99, 78.23))) * 43758.5453);
	float side = fract(roll * 57.0) < 0.5 ? -1.0 : 1.0;
	float layer = (roll < patched_share ? PATCHED : PLAIN) + step(0.5, fract(roll * 131.0));
	vec2 dx = dFdx(uv) * side;
	vec2 dy = dFdy(uv) * side;
	vec3 at = vec3(uv * side, layer);
	vec3 c = textureGrad(ground_patterns, at, dx, dy).rgb;
	t = vec2(0.0);
	if (view_dist < relief_to) {
		t = textureGrad(ground_normals, at, dx, dy).rg * 2.0 - 1.0;
		t *= relief * (roll < patched_share ? 1.8 : 1.0) * vec2(side, -side) * (1.0 - smoothstep(relief_to * 0.6, relief_to, view_dist));
	}
	float contrast = roll < patched_share ? patched_contrast : pattern_contrast;
	tone = 0.0;
	if (roll < patched_share) {
		tone = textureLod(ground_patterns, at, 3.0).g / pattern_mean.g - 1.0;
		tone = sign(tone) * max(abs(tone) - PATCH_FROM, 0.0);
		c *= max(1.0 + tone * patch_tone, 0.2);
	}
	return max(pattern_mean + (c - pattern_mean) * contrast, vec3(0.0)) * pattern_gain;
}
#endif

void fragment() {
	vec3 n = abs(world_normal);
	// Top-down on flat ground, side projection on steep faces (ramps, edges).
	vec2 uv = world_pos.xz;
	if (n.y < 0.6) {
		uv = n.x > n.z ? world_pos.zy : world_pos.xy;
	}
#ifdef ASPHALT_PATTERNS
	vec2 slope;
	float tone;
	vec3 base = asphalt(uv / tile_meters, length(VERTEX), slope, tone);
	if (n.y >= 0.6 && slope != vec2(0.0)) {
		vec3 rough = (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz;
		NORMAL = normalize(NORMAL + rough);
	}
#else
	vec3 base = texture(albedo_tex, uv / tile_meters).rgb;
#endif
	float noise = texture(puddle_tex, world_pos.xz / puddle_meters).r;
	float puddle = smoothstep(puddle_from, puddle_from + puddle_edge, noise);
	puddle *= step(0.6, n.y);
	float grazing = 1.0 - abs(dot(NORMAL, VIEW));
	puddle *= smoothstep(puddle_view_from, puddle_view_to, grazing);
	// Wetness from the weather (x): dry streets lose puddles and shine.
	float wet = clamp(weather.x, 0.0, 1.0);
	puddle *= smoothstep(0.25, 0.8, wet);
	SnowGround ground = snow_ground(world_pos, world_normal);
	float snow = ground.amount;
	puddle *= 1.0 - snow;
	base *= 1.0 - ground.contact * 0.45;
	ALBEDO = mix(base * mix(1.0, puddle_darken, puddle), ground.color, snow);
	if (snow > 0.0) {
		vec3 sn = (VIEW_MATRIX * vec4(ground.normal, 0.0)).xyz;
		NORMAL = normalize(mix(NORMAL, sn, snow));
	}
	ROUGHNESS = mix(mix(0.8, wet_roughness, wet), puddle_roughness, puddle);
#ifdef ASPHALT_PATTERNS
	ROUGHNESS = clamp(ROUGHNESS + tone * patch_gloss, 0.12, 0.95);
#endif
	ROUGHNESS = mix(ROUGHNESS, 0.9, snow);
	SPECULAR = specular_amount;
}
