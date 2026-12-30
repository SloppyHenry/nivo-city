// Neon Pixel City – Cozy Voxel-Gras GPU-Wind-Shader für Godot 4 (MultiMeshInstance3D)
// Includes gentle snow-cover sink so grass hides cleanly under deep winter snow.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_disable;
uniform float emission_strength : hint_range(0.0, 3.0) = 0.25;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.78;

uniform float wind_speed : hint_range(0.0, 6.0) = 2.0;
uniform float wind_strength : hint_range(0.0, 0.35) = 0.07;
uniform float wind_scale : hint_range(0.1, 4.0) = 0.65;
uniform float tone : hint_range(0.0, 1.0) = 0.6;
// Blades sink into the ground towards this distance from the camera (m).
uniform float reach = 26.0;
uniform float dense_reach = 9.0;
// Pressed by cars and feet: lean in red and green, how far down in blue; repeats every span (m).
uniform sampler2D press_map : filter_linear, repeat_enable;
uniform float press_span = 54.4;
uniform vec2 wind_dir = vec2(0.85, 0.52);

// The ground around the field. x = 1: terrain (terrain_core.gdshaderinc), a color without light;
// 0: plain areas in the light, where short blades stand on a lawn and tall ones on a meadow.
uniform float on_terrain = 0.0;
uniform sampler2D ground_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 meadow_mean = vec3(0.0645, 0.1286, 0.042);
uniform vec3 moon_color : source_color = vec3(0.91, 0.89, 1.0);
uniform vec3 shade_color : source_color = vec3(0.55, 0.62, 0.95);
uniform float night_gain = 0.858;
uniform vec3 lawn_color : source_color = vec3(0.114, 0.2, 0.149);
uniform vec3 meadow_color : source_color = vec3(0.082, 0.125, 0.102);
uniform float lawn_glow = 0.3;
global uniform vec4 weather;

// Glow left at this distance, so the field ends without an edge.
varying float glow;
// Color of the ground below the patch, and how far the blades have taken it on.
varying vec3 ground;
varying float blend;

// Level meadow of the terrain at a place, as terrain_night() shows it.
vec3 terrain_meadow(vec3 at, vec3 eye) {
	float broad = textureLod(ground_noise, at.xz / 230.0, 0.0).r;
	float spot = textureLod(ground_noise, at.zx / 47.0, 0.0).r;
	vec3 color = meadow_mean * mix(0.8, 1.2, broad) * mix(0.9, 1.1, spot);
	color *= 1.0 + 0.4 * clamp(at.y / 120.0, 0.0, 1.0);
	color *= (shade_color * 0.45 + moon_color * 0.62) * 0.96;
	float wet = smoothstep(0.55, 1.0, weather.x);
	color *= mix(1.0, 0.6, wet);
	color += moon_color * wet * pow(1.0 - clamp(eye.y, 0.0, 1.0), 4.0) * 0.02;
	return color * night_gain;
}

void vertex() {
	float shrink = 1.0 - smoothstep(0.15, 0.55, ws_cover());
	vec3 root = MODEL_MATRIX[3].xyz;
	if (COLOR.r > 0.5) {
		shrink *= 1.0 - smoothstep(0.55, 1.0,
			distance(root.xz, CAMERA_POSITION_WORLD.xz) / dense_reach);
	}
	float far = distance(root.xz, CAMERA_POSITION_WORLD.xz) / reach;
	// No circle: the field ends earlier in some places than in others, never later.
	far += 0.3 * smoothstep(0.3, 0.7, textureLod(ground_noise, root.xz / 31.0, 0.0).r);
	shrink *= 1.0 - smoothstep(0.55, 0.97, far);
	blend = smoothstep(0.25, 0.85, far);
	if (on_terrain > 0.5) {
		ground = terrain_meadow(root, normalize(CAMERA_POSITION_WORLD - root));
	} else {
		ground = length(MODEL_MATRIX[1].xyz) < 0.25 ? lawn_color : meadow_color;
	}
	glow = 1.0 - 0.85 * smoothstep(0.25, 0.9, far);
	if (shrink <= 0.01) {
		VERTEX = vec3(0.0);
	} else {
		// The root (UV.y = 1) stands still, the tip (UV.y = 0) swings.
		float bend = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.8);
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 dir = normalize(wind_dir);
		float phase = dot(world_pos.xz, dir) * wind_scale - TIME * wind_speed;
		float wave = 0.4 + sin(phase) + 0.35 * sin(phase * 2.13 + world_pos.x * 1.7);
		float tall = length(MODEL_MATRIX[1].xyz);
		vec4 pressed = texture(press_map, world_pos.xz / press_span);
		float down = pressed.b;
		vec2 sway = dir * wave * wind_strength * bend * min(tall * 3.0, 1.0) * (1.0 - down);
		vec3 push = vec3(sway.x, -length(sway) * 0.18, sway.y);
		push.xz += (pressed.rg * 255.0 - 128.0) / 127.0 * tall * 0.85 * (1.0 - UV.y);
		VERTEX.y *= 1.0 - 0.85 * down;
		// From world to the turned and scaled patch: all lean the same way.
		mat3 m = mat3(MODEL_MATRIX);
		VERTEX.y *= shrink;
		VERTEX += shrink * vec3(
			dot(push, m[0]) / dot(m[0], m[0]),
			dot(push, m[1]) / dot(m[1], m[1]),
			dot(push, m[2]) / dot(m[2], m[2]));
	}
}

void fragment() {
	if (ws_cover() >= 0.55) {
		discard;
	}
	// Lit from above on both faces.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 blade = texture(albedo_tex, UV).rgb * tone * mix(0.5, 1.0, glow);
	ALBEDO = mix(blade, ground * (1.0 - on_terrain), blend);
	ROUGHNESS = roughness_val;
	EMISSION = texture(emission_tex, UV).rgb * emission_strength * tone * glow * (1.0 - blend);
	EMISSION += ground * blend * mix(lawn_glow, 1.0, on_terrain);
}
