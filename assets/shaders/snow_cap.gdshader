// Snow caps on buildings (SnowCaps): slabs on every upward face whose
// thickness grows with the snow cover; UV.x = 1 marks the top of a slab.
// Without snow they collapse to nothing and are discarded.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://assets/shaders/weather_snow.gdshaderinc"

// Thickness at full cover in m.
uniform float max_thickness = 0.36;
// How far the top edge leans out over the edge at full cover in m.
uniform float overhang = 0.22;
// How far the lip hangs down below the edge at full cover in m.
uniform float droop = 0.14;

varying vec3 v_world;
varying float v_top;

void vertex() {
	// Wide caps (roofs) grow in voxel steps (quarters of the full thickness);
	// narrow ones (sills, ledges) grow smoothly and stay thin: UV.y = size.
	float smooth_cover = smoothstep(0.03, 0.6, ws_cover());
	float stepped = ceil(smooth_cover * 4.0) / 4.0;
	float size = UV.y;
	float cover = mix(smooth_cover, stepped, step(0.6, size)) * size;
	VERTEX.y += 0.004 + UV.x * max_thickness * cover;
	// Overhang: the whole lip leans out over the edge, its foot hangs down a
	// little (corners: diagonal push), so the cap reads as lying on the roof.
	float lean = mix(0.7, 1.0, UV.x);
	VERTEX.xz += UV2 * lean * overhang * cover;
	float border = clamp(length(UV2), 0.0, 1.0);
	VERTEX.y -= (1.0 - UV.x) * border * droop * cover;
	v_top = UV.x;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (ws_cover() < 0.03) {
		discard;
	}
	// Top: soft undulation; sides: a little darker towards the foot.
	vec3 c = snow_color(v_world);
	ALBEDO = c * mix(0.82, 1.0, v_top);
	EMISSION = c * SNOW_FILL;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
