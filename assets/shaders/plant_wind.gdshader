// Nivo City: shared plant shader (grass, flowers, bushes, tree crowns).
// Port of the neonpixel-gras pflanzen_wind.gdshader; the global uniforms plant_wind /
// plant_touch_0..7 are declared in project.godot [shader_globals] and set by
// PlantMotion at runtime.
// Bends voxel plants per vertex: wind (global gusts) + touch (player, NPCs, cars).
// Weight = height above the mesh origin / biege_hoehe (the foot stays, the tip bends most).
// Also works for MultiMesh (MODEL_MATRIX contains the instance transform).
shader_type spatial;
render_mode depth_draw_opaque;
#include "res://assets/shaders/weather_snow.gdshaderinc"

// Voxel edge of the plant models (snow lip on side faces).
uniform float voxel_size = 0.1;
varying vec3 v_world;
varying vec3 v_normal;
varying float v_height;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float roughness = 0.9;
uniform float bend_height = 0.3;      // m, from the extra `biege_hoehe_m`
uniform float stiffness = 1.0;        // from the extra `steifheit` (larger = stiffer)
uniform float wind_factor = 1.0;      // damping per plant species (tree crowns ~0.3)
// Night look: green under the violet/magenta city light turns grey (complementary
// colors). Plants therefore take less of that light and glow faintly in their
// own color, like the dark green crowns of the look reference.
uniform float lit_share = 0.55;
uniform float self_light = 0.2;

// Global parameters, set by PlantMotion at runtime.
global uniform vec4 plant_wind;       // xy = direction (world XZ), z = strength 0..1, w = gust speed
global uniform vec4 plant_touch_0;    // xyz = position, w = radius (0 = off)
global uniform vec4 plant_touch_1;
global uniform vec4 plant_touch_2;
global uniform vec4 plant_touch_3;
global uniform vec4 plant_touch_4;
global uniform vec4 plant_touch_5;
global uniform vec4 plant_touch_6;
global uniform vec4 plant_touch_7;

vec2 push_of(vec4 t, vec3 world_pos) {
	if (t.w <= 0.0) return vec2(0.0);
	vec2 r = world_pos.xz - t.xz;
	float d = length(r);
	float height = clamp(1.0 - abs(world_pos.y - t.y) / (t.w + bend_height), 0.0, 1.0);
	float f = clamp(1.0 - d / t.w, 0.0, 1.0);
	return (r / max(d, 0.001)) * f * f * height;
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = clamp(VERTEX.y / max(bend_height, 0.01), 0.0, 1.0);
	w *= w;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.73 + origin.z * 0.41;
	float t = TIME * max(plant_wind.w, 0.1);
	float gust = sin(t + phase) * 0.5 + 0.5;
	gust = gust * 0.7 + sin(t * 2.7 + phase * 3.0) * 0.15 + sin(t * 6.1 + world_pos.x * 4.0) * 0.05;
	vec2 wind = normalize(plant_wind.xy + vec2(0.0001)) * plant_wind.z * gust * wind_factor;
	vec2 push = push_of(plant_touch_0, world_pos) + push_of(plant_touch_1, world_pos)
		+ push_of(plant_touch_2, world_pos) + push_of(plant_touch_3, world_pos)
		+ push_of(plant_touch_4, world_pos) + push_of(plant_touch_5, world_pos)
		+ push_of(plant_touch_6, world_pos) + push_of(plant_touch_7, world_pos);
	float pl = length(push);
	if (pl > 1.0) push /= pl;
	vec2 off = (wind * 0.35 + push * 0.8) * bend_height * w / max(stiffness, 0.1);
	world_pos.xz += off;
	world_pos.y -= dot(off, off) / max(bend_height, 0.01) * 0.5;   // The tip sinks slightly when bending
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	v_world = world_pos;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_height = clamp(VERTEX.y / max(bend_height, 0.01), 0.0, 1.0);
}

void fragment() {
	ALBEDO = albedo.rgb * lit_share;
	ROUGHNESS = roughness;
	EMISSION = emission * emission_energy + albedo.rgb * self_light;
	// Snow rests on the upper crown; it hides the plant's own glow.
	float snow = snow_foliage(v_world, snow_face_normal(v_world), v_height, voxel_size);
	ALBEDO = mix(ALBEDO, snow_color(v_world), snow);
	EMISSION = EMISSION * (1.0 - snow) + snow_color(v_world) * SNOW_FILL * snow;
	ROUGHNESS = mix(ROUGHNESS, 0.85, snow);
}
