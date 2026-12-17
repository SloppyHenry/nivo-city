// Voxel snow near the camera (SnowVoxels): columns of `cell` m on a grid that
// starts at `origin`. Column height = ground (base_tex) + layers of STEP m.
// The layers come from the drift field and the cover: thin cover leaves
// single blocky patches, more cover stacks layers, so the borders form
// stairs. Ruts and footprints (snow_trail) take layers away. Walls between
// columns reach down to the neighbour's top; tops get a soft bevel at edges
// that drop, so the blocks read as soft voxels.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://assets/shaders/weather_snow.gdshaderinc"

uniform sampler2D base_tex : filter_nearest;
uniform vec2 origin;
uniform float cells = 128.0;
uniform float cell = 0.25;
uniform bool ready = false;

// Height of one layer and number of layers at full cover.
const float STEP = 0.08;
const float LAYERS = 5.0;
// The outer ring fades to zero layers, so the field meets the flat shading.
const float RIM_CELLS = 10.0;
// Ground jumps larger than this between neighbours are walls: no snow wall.
const float MAX_JUMP = 0.4;

varying vec3 v_world;
varying vec2 v_local;   // position inside the column 0..1
varying vec4 v_drop;    // how far each neighbour (-x, +x, -z, +z) is lower, in layers
varying float v_level;

float base_at(vec2 c) {
	return textureLod(base_tex, (c + 0.5) / cells, 0.0).r;
}

// Snow layers of column c (whole numbers).
float layers_at(vec2 c) {
	vec2 xz = origin + (c + 0.5) * cell;
	float cover = ws_cover();
	if (cover <= 0.03) {
		return 0.0;
	}
	// Drift field with the same threshold as the flat snow: below it no snow,
	// above it more layers the deeper inside a drift.
	float t = ws_threshold();
	float f = ws_field(xz);
	float depth = (f - t) / max(1.0 - t, 0.05);
	float n = ceil(clamp(depth, 0.0, 1.0) * LAYERS * clamp(cover * 1.6, 0.0, 1.0));
	// Ruts: wheels and feet press layers down, deep tracks down to the ground.
	n -= floor(snow_trail(vec3(xz.x, 0.0, xz.y)) * (LAYERS + 1.0));
	// Nothing under crowns, bridges and canopies.
	n *= snow_open(vec3(xz.x, base_at(c), xz.y));
	// Fade out towards the border of the field.
	vec2 e = min(c, vec2(cells - 1.0) - c);
	float rim = clamp(min(e.x, e.y) / RIM_CELLS, 0.0, 1.0);
	n = min(n, floor(rim * LAYERS));
	return max(n, 0.0);
}

float top_at(vec2 c, out float base) {
	base = base_at(c);
	return base + 0.01 + layers_at(c) * STEP;
}

void vertex() {
	vec2 c = UV;
	float base;
	float top = top_at(c, base);
	float own = layers_at(c);
	v_level = own;
	int side = int(UV2.x + 0.5);
	vec2 nb = c;
	if (side == 1) nb.x -= 1.0;
	if (side == 2) nb.x += 1.0;
	if (side == 3) nb.y -= 1.0;
	if (side == 4) nb.y += 1.0;
	float y = top;
	if (side > 0 && UV2.y < 0.5) {
		float nbase;
		float ntop = top_at(clamp(nb, vec2(0.0), vec2(cells - 1.0)), nbase);
		// Down to the neighbour's top (or the own ground at walls/edges).
		y = abs(nbase - base) > MAX_JUMP ? base : min(ntop, top);
	}
	// Columns without snow collapse into the ground.
	if (own <= 0.0 || !ready) {
		y = base - 0.05;
	}
	vec3 p = vec3(origin.x + VERTEX.x * cell, y, origin.y + VERTEX.z * cell);
	VERTEX = p;
	v_world = p;
	v_local = fract((p.xz - origin) / cell);
	// Drop towards each neighbour in layers (for the soft bevel).
	v_drop.x = max(own - layers_at(c - vec2(1.0, 0.0)), 0.0);
	v_drop.y = max(own - layers_at(c + vec2(1.0, 0.0)), 0.0);
	v_drop.z = max(own - layers_at(c - vec2(0.0, 1.0)), 0.0);
	v_drop.w = max(own - layers_at(c + vec2(0.0, 1.0)), 0.0);
}

void fragment() {
	if (v_level <= 0.0) {
		discard;
	}
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (n.y > 0.5) {
		// Soft bevel: near an edge that drops, the top bends outward.
		const float B = 0.28;
		vec2 tilt = vec2(0.0);
		tilt.x -= step(0.5, v_drop.x) * (1.0 - smoothstep(0.0, B, v_local.x));
		tilt.x += step(0.5, v_drop.y) * (1.0 - smoothstep(0.0, B, 1.0 - v_local.x));
		tilt.y -= step(0.5, v_drop.z) * (1.0 - smoothstep(0.0, B, v_local.y));
		tilt.y += step(0.5, v_drop.w) * (1.0 - smoothstep(0.0, B, 1.0 - v_local.y));
		n = normalize(vec3(tilt.x * 0.9, 1.0, tilt.y * 0.9));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	vec3 col = SNOW_WHITE * mix(0.9, 1.0, clamp(v_level / LAYERS, 0.0, 1.0));
	col *= mix(1.0, 0.55, snow_trail(v_world));
	ALBEDO = col;
	EMISSION = col * SNOW_FILL;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
