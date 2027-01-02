// Wet street surface (wet_ground.gdshader: sidewalk slabs, plaza paving; wet_asphalt.gdshader:
// asphalt with patches in places, ASPHALT_PATTERNS): pixel texture in
// world space, glossy everywhere and mirror-like in puddles. The puddles come
// from a soft noise in world space, so they continue across mesh borders.
// Reflections: sky radiance always, SSR when the option "ssr" is on.
#include "res://assets/shaders/weather_snow.gdshaderinc"
#ifndef ASPHALT_PATTERNS
#define SL_PAVING
#include "res://assets/shaders/paving_relief.gdshaderinc"
#else
#include "res://assets/shaders/road_relief.gdshaderinc"
#endif
#include "res://assets/shaders/car_light.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;

#ifdef ASPHALT_PATTERNS
// Layers of TerrainGround.PATTERNS: plain asphalt from PLAIN, asphalt with patches from PATCHED.
uniform sampler2DArray ground_patterns : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_normals : filter_nearest_mipmap_anisotropic, repeat_enable;
// Asphalt color divided by the mean color of the patterns, and their contrast.
uniform vec3 pattern_gain = vec3(0.1);
uniform vec3 pattern_mean = vec3(0.08);
uniform float pattern_contrast = 2.0;
// Change of brightness and roughness by a patch: they show in the dark and in mirrored lights.
uniform float patch_tone = 0.3;
uniform float patch_gloss = 0.16;
// Strength of the relief; more of it would break up the mirrored lights.
uniform float relief = 0.3;
// Share of the tiles with patches and cracks.
uniform float patched_share = 0.22;
// Beyond this distance (m) the relief is no longer read.
uniform float relief_to = 30.0;
const float PLAIN = 10.0;
const float PATCHED = 12.0;
const float CAR_EVEN = 0.75;
#else
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
// 1 = the texture shows the slabs of RoadTextures.slab_texture, which get rounded edges.
uniform float slabs = 0.0;
// Size of a slab in pixels, pixels per meter; tilt of a slab, slope of its edges.
const vec2 SLAB = vec2(16.0, 8.0);
const float SLAB_PIXELS = 16.0;
const float SLAB_TILT = 0.09;
const float SLAB_EDGE = 0.55;
const float SLAB_TO = 26.0;
// Share of the mirrored lamps of cars on slabs, whose joints would glow red otherwise.
const float CAR_ON_SLABS = 0.4;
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
// tone = 1 light patch, -1 dark patch, -2 crack (alpha of the pattern); dark ones shine more.
vec3 asphalt(vec2 uv, float view_dist, out vec2 t, out float tone) {
	vec2 tile = floor(uv);
	float roll = fract(sin(dot(tile, vec2(12.99, 78.23))) * 43758.5453);
	float side = fract(roll * 57.0) < 0.5 ? -1.0 : 1.0;
	float layer = (roll < patched_share ? PATCHED : PLAIN) + step(0.5, fract(roll * 131.0));
	vec2 dx = dFdx(uv) * side;
	vec2 dy = dFdy(uv) * side;
	vec3 at = vec3(uv * side, layer);
	vec4 c = textureGrad(ground_patterns, at, dx, dy);
	t = vec2(0.0);
	if (view_dist < relief_to) {
		t = textureGrad(ground_normals, at, dx, dy).rg * 2.0 - 1.0;
		float strong = rr_slope(weather.x, relief) * (roll < patched_share ? 1.8 : 1.0);
		t *= vec2(side, -side) * strong * (1.0 - smoothstep(relief_to * 0.6, relief_to, view_dist));
	}
	tone = roll < patched_share ? c.a * 4.0 - 2.0 : 0.0;
	vec3 color = pattern_mean + (c.rgb - pattern_mean) * pattern_contrast;
	return rr_tone(max(color, vec3(0.0)) * pattern_gain * (1.0 + tone * patch_tone));
}
#endif

#ifndef ASPHALT_PATTERNS
// Slope of the paving at p (m): every slab lies a little askew and falls off at its joints.
vec2 slab_slope(vec2 p) {
	vec2 at = p * SLAB_PIXELS;
	float row = floor(at.y / SLAB.y);
	at.x -= mod(row, 2.0) * SLAB.x * 0.5;
	vec2 slab = vec2(floor(at.x / SLAB.x), row);
	vec2 in_slab = at - slab * SLAB;
	vec2 low = 1.0 - smoothstep(vec2(0.5), vec2(2.0), in_slab);
	vec2 high = 1.0 - smoothstep(vec2(0.0), vec2(1.2), SLAB - in_slab);
	vec2 roll = fract(sin(vec2(dot(slab, vec2(12.99, 78.23)), dot(slab, vec2(39.35, 11.14)))) * 4375.85);
	return (high - low) * SLAB_EDGE + (roll - 0.5) * 2.0 * SLAB_TILT;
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
	vec3 tar = n.y >= 0.6 ? rr_tar(world_pos.xz, length(VERTEX)) : vec3(0.0);
	slope += tar.yz;
	base *= 1.0 - 0.6 * tar.x;
	if (n.y >= 0.6 && slope != vec2(0.0)) {
		vec3 rough = (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz;
		NORMAL = normalize(NORMAL + rough);
	}
#else
	Paving stones = Paving(uv, 1.0, vec2(0.0), 0.0, 0.0, 0.0);
	bool rough_stones = slabs > 0.5 && n.y >= 0.6 && paving_relief.y > 0.0;
	if (rough_stones) {
		vec3 look = normalize(world_pos - CAMERA_POSITION_WORLD);
		stones = paving(uv, look, length(VERTEX), smoothstep(0.88, 1.0, weather.x));
	}
	vec3 base = textureGrad(albedo_tex, stones.at / tile_meters, dFdx(uv), dFdy(uv)).rgb;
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
#ifndef ASPHALT_PATTERNS
	if (rough_stones) {
		float bare = (1.0 - snow) * (1.0 - puddle);
		vec3 lean = vec3(stones.lean.x, 0.0, stones.lean.y) * bare;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean, 0.0)).xyz);
		float open = mix(PR_JOINT, 1.0, smoothstep(0.0, 0.7, stones.height));
		AO = mix(1.0, open, 1.0 - snow);
		AO_LIGHT_AFFECT = 0.6;
		ALBEDO *= mix(1.0, sqrt(open), 1.0 - snow);
		stones.depth *= 1.0 - snow;
	}
#endif
	if (snow > 0.0) {
		vec3 sn = (VIEW_MATRIX * vec4(ground.normal, 0.0)).xyz;
		NORMAL = normalize(mix(NORMAL, sn, snow));
	}
	ROUGHNESS = mix(mix(0.8, wet_roughness, wet), puddle_roughness, puddle);
#ifdef ASPHALT_PATTERNS
	ROUGHNESS = clamp(ROUGHNESS + tone * patch_gloss - tar.x * 0.22, 0.12, 0.95);
#endif
#ifndef ASPHALT_PATTERNS
	if (rough_stones) {
		ROUGHNESS = clamp(ROUGHNESS + stones.gloss * PR_GLOSS, 0.12, 0.95);
		ROUGHNESS = mix(ROUGHNESS, PR_WATER_ROUGH, stones.water);
	}
#endif
	ROUGHNESS = mix(ROUGHNESS, 0.9, snow);
	SPECULAR = specular_amount;
#ifndef ASPHALT_PATTERNS
	SPECULAR = rough_stones ? mix(PR_SPECULAR, specular_amount, puddle) : SPECULAR;
#endif
	EMISSION = ALBEDO * SL_CITY * (1.0 - snow) * sqrt(AO);
	if (street_light_grid.z > 0.5 || car_light_grid.z > 0.5) {
		vec3 wn = mat3(INV_VIEW_MATRIX) * NORMAL;
#ifndef ASPHALT_PATTERNS
		if (slabs > 0.5 && n.y >= 0.6 && !rough_stones) {
			vec2 lean = slab_slope(world_pos.xz) * (1.0 - snow) * (1.0 - puddle);
			lean *= 1.0 - smoothstep(SLAB_TO * 0.4, SLAB_TO, length(VERTEX));
			wn = normalize(wn + vec3(lean.x, 0.0, lean.y));
		}
#endif
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world_pos);
#ifdef ASPHALT_PATTERNS
		StreetLight sl = street_light(world_pos, wn, eye, max(ROUGHNESS, 0.2), wet * (1.0 - snow));
#else
		float gloss = wet * (1.0 - snow);
		StreetLight sl = street_light(world_pos, wn, eye, max(ROUGHNESS, 0.2), gloss, stones);
#endif
		StreetLight cl = car_light(world_pos, wn, eye, max(ROUGHNESS, 0.2), cl_gloss(wet) * (1.0 - snow));
		// The low beams rake over the ground: with its full contrast every grain would sparkle.
		vec3 raked = sl_ground(ALBEDO);
#ifdef ASPHALT_PATTERNS
		raked = mix(raked, sl_ground(rr_tone(pattern_mean * pattern_gain)), CAR_EVEN * (1.0 - snow));
#else
		cl.shine *= CAR_ON_SLABS;
#endif
		EMISSION += (sl_ground(ALBEDO) * sl.spread + raked * cl.spread) * SL_GROUND;
		EMISSION += min((sl.shine + cl.shine) * SL_SHINE, vec3(1.0));
	}
}
