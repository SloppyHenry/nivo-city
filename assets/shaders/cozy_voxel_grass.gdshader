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
uniform float dense_reach = 12.0;
// Pressed by cars and feet: lean in red and green, how far down in blue; repeats every span (m).
uniform sampler2D press_map : filter_linear, repeat_enable;
uniform float press_span = 54.4;
uniform vec2 wind_dir = vec2(0.85, 0.52);

// Glow left at this distance, so the field ends without an edge.
varying float glow;

void vertex() {
	float shrink = 1.0 - smoothstep(0.15, 0.55, ws_cover());
	vec3 root = MODEL_MATRIX[3].xyz;
	if (COLOR.r > 0.5) {
		shrink *= 1.0 - smoothstep(0.55, 1.0,
			distance(root.xz, CAMERA_POSITION_WORLD.xz) / dense_reach);
	}
	float far = distance(root.xz, CAMERA_POSITION_WORLD.xz) / reach;
	shrink *= 1.0 - smoothstep(0.6, 0.97, far);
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
	ALBEDO = texture(albedo_tex, UV).rgb * tone * mix(0.5, 1.0, glow);
	ROUGHNESS = roughness_val;
	EMISSION = texture(emission_tex, UV).rgb * emission_strength * tone * glow;
}
