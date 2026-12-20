// Snow caps (SnowCaps): slabs on every upward face whose thickness grows with
// the snow cover. UV.x: 0 foot, SHOULDER top of the wall, 1 top; border walls
// end in a 45° chamfer up to the flat top. UV.y = size (narrow faces get thin
// caps), UV2 = outward direction of border points. The top keeps a flat
// normal; only the chamfer and the wall top get rounded normals, so lamps
// draw a soft highlight along the edge. Without snow everything collapses.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://assets/shaders/weather_snow.gdshaderinc"

// Thickness at full cover in m.
uniform float max_thickness = 0.36;
// How far the shoulder leans out over the edge at full cover in m.
uniform float overhang = 0.22;
// How far the lip hangs down below the edge at full cover in m.
uniform float droop = 0.14;
// Number of voxel steps the cap grows in (wide caps).
uniform float steps = 4.0;
// Soft (snow banks): grows smoothly, edges strongly rounded, no voxel steps.
uniform bool soft = false;
// true: thickness scales with the face size (narrow ledges stay thin);
// false: always full (plants).
uniform bool by_size = true;
// Faces this wide (m) count as full size; UV.y holds width / 2 m (SnowCaps).
uniform float full_width = 2.0;
// Share of the snow that stays (cars: blows off while driving).
instance uniform float snow_keep = 1.0;

const float SHOULDER = 0.78;

varying vec3 v_world;
varying float v_top;
varying float v_edge;

void vertex() {
	// Wide caps (roofs, cars) grow in voxel steps; narrow ones (sills, ledges)
	// grow smoothly and stay thin.
	float smooth_cover = smoothstep(0.03, 0.6, ws_cover()) * snow_keep;
	float stepped = ceil(smooth_cover * steps - 0.001) / steps;
	float size = by_size ? clamp(UV.y * 2.0 / full_width, 0.0, 1.0) : 1.0;
	float cover = (soft ? smooth_cover : mix(smooth_cover, stepped, step(0.6, size))) * size;
	float thick = max_thickness * cover;
	float border = clamp(length(UV2), 0.0, 1.0);
	bool wall = NORMAL.y < 0.5;
	VERTEX.y += 0.004 + UV.x * thick;
	// Overhang: foot a bit in, shoulder fully out, top edge set back by the
	// chamfer width (45°): the edge is bevelled, the top stays flat.
	float chamfer = (1.0 - SHOULDER) * thick;
	float push = UV.x < SHOULDER - 0.01
		? mix(0.75, 1.0, UV.x / SHOULDER) * overhang * cover
		: (UV.x < 0.99 ? overhang * cover : max(overhang * cover - chamfer, 0.0));
	VERTEX.xz += UV2 * push;
	VERTEX.y -= (1.0 - smoothstep(0.0, SHOULDER, UV.x)) * border * droop * cover;
	// Weighted normals: top faces stay straight up; on the walls the normal
	// turns upward towards the chamfer, so the edge reads round.
	if (wall) {
		vec3 out_dir = normalize(vec3(NORMAL.x, 0.0, NORMAL.z));
		float up = UV.x > 0.99 ? 2.2 : (UV.x > SHOULDER - 0.01 ? 0.55 : 0.0);
		if (soft) {
			up = UV.x > 0.99 ? 4.0 : (UV.x > SHOULDER - 0.01 ? 1.4 : 0.35);
		}
		NORMAL = normalize(out_dir + vec3(0.0, up, 0.0));
	}
	v_edge = wall ? 1.0 : 0.0;
	v_top = UV.x;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (thick < 0.002) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (ws_cover() < 0.03 || snow_keep < 0.02) {
		discard;
	}
	// Flat top white; walls a little darker towards the foot (contact shade).
	vec3 c = snow_color(v_world);
	float foot = soft ? 0.88 : 0.72;
	float shade = mix(mix(foot, 1.0, smoothstep(0.0, SHOULDER, v_top)), 1.0, 1.0 - v_edge);
	ALBEDO = c * shade;
	EMISSION = c * SNOW_FILL * shade;
	ROUGHNESS = mix(0.85, 0.6, v_edge * step(SHOULDER, v_top));
	SPECULAR = 0.35;
}
