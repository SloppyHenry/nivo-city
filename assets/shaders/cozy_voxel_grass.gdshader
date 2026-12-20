// Neon Pixel City – Cozy Voxel-Gras GPU-Wind-Shader für Godot 4 (MultiMeshInstance3D)
// Includes gentle snow-cover sink so grass hides cleanly under deep winter snow.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_disable;
uniform float emission_strength : hint_range(0.0, 3.0) = 0.25;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.78;

uniform float wind_speed : hint_range(0.0, 6.0) = 2.0;
uniform float wind_strength : hint_range(0.0, 0.35) = 0.07;
uniform float wind_scale : hint_range(0.1, 4.0) = 0.65;
uniform vec2 wind_dir = vec2(0.85, 0.52);

void vertex() {
	float snow = ws_cover();
	float shrink = 1.0 - smoothstep(0.15, 0.55, snow);
	if (shrink <= 0.01) {
		VERTEX = vec3(0.0);
	} else {
		float bend = pow(clamp(UV.y, 0.0, 1.0), 1.8);
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 dir = normalize(wind_dir);
		float phase = dot(world_pos.xz, dir) * wind_scale + TIME * wind_speed;
		float wave = sin(phase) + 0.35 * sin(phase * 2.13 + world_pos.x * 1.7);
		float sway = wave * wind_strength * bend;
		VERTEX *= shrink;
		VERTEX.x += sway * dir.x;
		VERTEX.z += sway * dir.y;
		VERTEX.y -= abs(sway) * 0.18 * bend;
	}
}

void fragment() {
	if (ws_cover() >= 0.55) {
		discard;
	}
	vec3 col = texture(albedo_tex, UV).rgb;
	ALBEDO = col;
	ROUGHNESS = roughness_val;
	EMISSION = texture(emission_tex, UV).rgb * emission_strength;
}
