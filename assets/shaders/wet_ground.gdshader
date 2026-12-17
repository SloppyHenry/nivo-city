// Wet street surface (asphalt, sidewalk slabs, plaza paving): pixel texture in
// world space, glossy everywhere and mirror-like in puddles. The puddles come
// from a soft noise in world space, so they continue across mesh borders.
// Reflections: sky radiance always, SSR when the option "ssr" is on.
shader_type spatial;
#include "res://assets/shaders/weather_snow.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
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

void fragment() {
	vec3 n = abs(world_normal);
	// Top-down on flat ground, side projection on steep faces (ramps, edges).
	vec2 uv = world_pos.xz;
	if (n.y < 0.6) {
		uv = n.x > n.z ? world_pos.zy : world_pos.xy;
	}
	vec3 base = texture(albedo_tex, uv / tile_meters).rgb;
	float noise = texture(puddle_tex, world_pos.xz / puddle_meters).r;
	float puddle = smoothstep(puddle_from, puddle_from + puddle_edge, noise);
	puddle *= step(0.6, n.y);
	float grazing = 1.0 - abs(dot(NORMAL, VIEW));
	puddle *= smoothstep(puddle_view_from, puddle_view_to, grazing);
	// Wetness from the weather (x): dry streets lose puddles and shine.
	float wet = clamp(weather.x, 0.0, 1.0);
	puddle *= smoothstep(0.25, 0.8, wet);
	float snow = snow_amount(world_pos, world_normal);
	puddle *= 1.0 - snow;
	base *= 1.0 - snow_contact(world_pos, world_normal) * 0.45;
	ALBEDO = mix(base * mix(1.0, puddle_darken, puddle), snow_color(world_pos), snow);
	if (snow > 0.0) {
		vec3 sn = (VIEW_MATRIX * vec4(snow_world_normal(world_pos, world_normal), 0.0)).xyz;
		NORMAL = normalize(mix(NORMAL, sn, snow));
	}
	ROUGHNESS = mix(mix(0.8, wet_roughness, wet), puddle_roughness, puddle);
	ROUGHNESS = mix(ROUGHNESS, 0.9, snow);
	SPECULAR = specular_amount;
}
