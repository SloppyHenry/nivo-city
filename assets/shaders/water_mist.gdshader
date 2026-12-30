// Thin drifting mist layer just above the water: procedural noise in world
// space, slowly drifting. Several stacked layers give the depth.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 mist_color : source_color;
uniform float opacity = 0.18;
uniform float scale = 0.06;
uniform vec2 drift = vec2(0.6, 0.25);
uniform float seed = 0.0;
// Seen from above the layers would lie on the water like mud: the mist shows at a flat angle
// (sine of the view angle down) and fades out far away (m), where patches run together.
uniform vec2 steep = vec2(0.08, 0.42);
uniform vec2 far = vec2(120.0, 420.0);

#include "res://src/world/terrain/water/sea_cells.gdshaderinc"

varying vec3 world_pos;
varying float wet;

// Integer hash: with fract(sin()) the graphics compiler rounds the two sides of a cell border
// differently, neighboring cells then disagree about their shared corner (hard straight edges).
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float((h ^ (h >> 13u)) & 0xffffu) / 65535.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wet = COLOR.a;
}

void fragment() {
	if (other_sea(world_pos.xz)) {
		discard;
	}
	vec2 p = world_pos.xz * scale + drift * TIME * 0.02 + seed;
	float n = noise(p) * 0.6 + noise(p * 2.3 - drift * TIME * 0.01) * 0.4;
	float mist = smoothstep(0.35, 0.85, n);
	vec3 way = world_pos - CAMERA_POSITION_WORLD;
	float dist = length(way);
	float near = smoothstep(2.0, 12.0, dist);
	float flat_view = 1.0 - smoothstep(steep.x, steep.y, abs(way.y) / max(dist, 0.001));
	float close = 1.0 - smoothstep(far.x, far.y, dist);
	ALBEDO = mist_color;
	ALPHA = mist * near * flat_view * close * opacity * wet;
}
