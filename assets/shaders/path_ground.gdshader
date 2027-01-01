shader_type spatial;
// Forest path, gravel path and gravel yards ([PathTextures]): block patterns of [TerrainGround]
// (1 block = 3 cm) in world space. A path ends in single blocks at an uneven rim, so the ground
// beside it shows between them; its middle is trodden, rain gathers there first.
#include "res://assets/shaders/weather_snow.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;

// Layers of TerrainGround.PATTERNS (color, height in alpha) and their relief (green up).
uniform sampler2DArray ground_patterns : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_normals : filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
// First layer of the loose ground and of the trodden earth on it, and their tint.
uniform float loose = 16.0;
uniform float trodden = 16.0;
uniform vec3 loose_tone = vec3(1.0);
uniform vec3 trodden_tone = vec3(1.0);
// Half the width of the path in m; 0 = a yard without rim and tracks.
uniform float half_width = 0.0;
// Distance of the tracks from the middle, and their half width (m).
uniform float track_at = 0.0;
uniform float track_wide = 0.4;
// How much more water stands in the tracks than beside them.
uniform float track_water = 0.14;

// As in terrain_core.gdshaderinc; relief from 3 on.
uniform int detail = 3;
// Color of the sky on puddles at a flat angle.
uniform vec3 sheen : source_color = vec3(0.9, 0.9, 1.0);

const float TILE = 4.0;
const float BLOCKS = 32.0;
// Beyond this distance (m) neither relief nor single blocks at the rim.
const float NEAR = 40.0;
// The rim reaches this far into the path (m) and ends in clods of this size. From where a clod
// is smaller than a few pixels (far, at a flat angle) the rim is a smooth line.
const float RIM_IN = 0.65;
const float CLOD = 0.0625;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 at = world_pos.xz;
	float off = abs(UV.x);
	float broad = texture(noise_tex, at / 47.0).r;
	float fine = texture(noise_tex, at.yx / 8.0).r;
	float grain = ws_hash(floor(at * BLOCKS));
	float close = 1.0 - smoothstep(NEAR * 0.5, NEAR, length(VERTEX));
	vec2 pixel = fwidth(at);
	// First of all, and without the patterns: the depth pass runs the shader up to here as well.
	if (half_width > 0.0 && off > half_width - RIM_IN) {
		float rim = half_width + 0.1 + (fine - 0.5) * 0.7 + (broad - 0.5) * 0.3 - off;
		float clods = 1.0 - smoothstep(0.12, 0.35, max(pixel.x, pixel.y) / CLOD);
		if (rim + (ws_hash(floor(at / CLOD)) - 0.5) * 0.3 * clods < 0.0) {
			discard;
		}
	}
	float variant = step(0.5, broad + (grain - 0.5) * 0.08);
	// The branches below need the size of a pixel on the ground, taken outside of them.
	vec2 at_x = dFdx(at) / TILE;
	vec2 at_y = dFdy(at) / TILE;
	vec4 ground = texture(ground_patterns, vec3(at / TILE, loose + variant));
	float layer = loose + variant;
	float track = 0.0;
	if (half_width > 0.0) {
		float side = (off - track_at + (broad - 0.5) * 0.3) / track_wide;
		track = exp(-side * side) * smoothstep(0.2, 0.5, fine + 0.15);
	}
	vec3 color = ground.rgb * loose_tone;
	// Trodden earth wins where the loose ground is low: leaves and stones stay on top.
	if (track > 0.02) {
		vec4 earth = ground;
		if (trodden != loose) {
			earth = textureGrad(ground_patterns, vec3(at / TILE, trodden + variant), at_x, at_y);
		}
		if (track + (earth.a - ground.a) * 0.5 > 0.5) {
			color = earth.rgb * trodden_tone;
			ground.a = earth.a;
			layer = trodden + variant;
		}
	}
	color *= mix(0.82, 1.18, broad) * (1.0 - track * 0.16);
	// In dry weather the city stays at WeatherView.MIN_WET for its shining asphalt; earth is dry.
	float wet = smoothstep(0.86, 1.0, weather.x);
	float hollow = fine * 0.55 + broad * 0.45 + track * track_water - ground.a * 0.08;
	float puddle = smoothstep(0.5, 0.54, hollow) * smoothstep(0.4, 0.9, wet);
	puddle *= step(0.6, world_normal.y);
	if (close > 0.0 && detail >= 3) {
		vec2 slope = textureGrad(ground_normals, vec3(at / TILE, layer), at_x, at_y).rg * 2.0 - 1.0;
		slope *= close * (1.0 - puddle) * (1.0 - track * 0.4);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(slope.x, 0.0, -slope.y, 0.0)).xyz);
	}
	color *= mix(1.0, 0.75, wet) * mix(1.0, 0.55, puddle);
	SnowGround snowy = snow_ground(world_pos, world_normal);
	float snow = snowy.amount;
	puddle *= 1.0 - snow;
	ALBEDO = mix(color * (1.0 - snowy.contact * 0.45), snowy.color, snow);
	if (snow > 0.0) {
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(snowy.normal, 0.0)).xyz, snow));
	}
	ROUGHNESS = mix(mix(mix(0.95, 0.6, wet), 0.1, puddle), 0.9, snow);
	SPECULAR = mix(0.3, 0.5, puddle);
	float flat_view = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = sheen * puddle * flat_view * 0.07;
}
