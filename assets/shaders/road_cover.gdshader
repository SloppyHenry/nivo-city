shader_type spatial;
// Manholes, drains, patches and cracks on the asphalt ([StreetCovers]). UV: place on the cover,
// plus twice its layer in x. Colors are brightened like the asphalt (wet_ground.gdshaderinc).
#include "res://assets/shaders/weather_snow.gdshaderinc"
#include "res://assets/shaders/car_light.gdshaderinc"
#include "res://assets/shaders/road_relief.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray covers : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray cover_normals : filter_nearest_mipmap_anisotropic, repeat_disable;
uniform vec3 gain = vec3(0.1);
uniform float relief = 0.6;
// Iron stands out from the asphalt around it.
uniform float iron_light = 2.4;

// Layers from here on are cracks and patches: asphalt, not iron.
const float ASPHALT_FROM = 3.5;
const float RELIEF_TO = 30.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying flat float layer;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	layer = floor(UV.x * 0.5);
	UV.x -= layer * 2.0;
}

void fragment() {
	vec4 cover = texture(covers, vec3(UV, layer));
	if (cover.a < 0.5) {
		discard;
	}
	if (length(VERTEX) < RELIEF_TO) {
		// Directions of the picture on the street, from its change per pixel.
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec2 ux = dFdx(UV);
		vec2 uy = dFdy(UV);
		float turn = sign(ux.x * uy.y - uy.x * ux.y);
		vec3 right = normalize((px * uy.y - py * ux.y) * turn + vec3(1e-9));
		vec3 down = normalize((py * ux.x - px * uy.x) * turn + vec3(1e-9));
		vec2 slope = texture(cover_normals, vec3(UV, layer)).rg * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + (right * slope.x - down * slope.y) * relief);
	}
	float iron = step(layer, ASPHALT_FROM);
	float wet = clamp(weather.x, 0.0, 1.0);
	SnowGround snowy = snow_ground(world_pos, world_normal);
	vec3 color = cover.rgb * gain * mix(1.0, iron_light, iron) * (1.0 - snowy.contact * 0.45);
	color = iron > 0.5 ? color * (1.0 + RR_LIGHT * road_relief) : rr_tone(color);
	ALBEDO = mix(color, snowy.color, snowy.amount);
	ROUGHNESS = mix(mix(mix(0.8, 0.55, iron), mix(0.34, 0.24, iron), wet), 0.9, snowy.amount);
	SPECULAR = 0.5;
	EMISSION = ALBEDO * SL_CITY * (1.0 - snowy.amount);
	if (street_light_grid.z + car_light_grid.z > 0.5) {
		vec3 wn = mat3(INV_VIEW_MATRIX) * NORMAL;
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world_pos);
		float open = 1.0 - snowy.amount;
		StreetLight sl = street_light(world_pos, wn, eye, max(ROUGHNESS, 0.2), wet * open);
		StreetLight cl = car_light(world_pos, wn, eye, max(ROUGHNESS, 0.2), cl_gloss(wet) * open);
		EMISSION += sl_ground(ALBEDO) * (sl.spread + cl.spread) * SL_GROUND;
		EMISSION += min((sl.shine + cl.shine) * SL_SHINE, vec3(1.0));
	}
}
