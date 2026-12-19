// Voxel snow near the camera (SnowVoxels): columns of `cell` m on a grid that
// starts at `origin`. Column height = ground (base_tex) + layers of STEP m.
// The layers come from the drift field and the cover: thin cover leaves
// single blocky patches, more cover stacks layers, so the borders form
// stairs. Ruts and footprints (snow_trail) take layers away. Walls between
// columns reach down to the neighbour's top. Neighbours of equal height merge
// into one flat top; only free edges (steps, rut and curb edges) get a 45°
// rounding, a small cushion overhang and a contact shadow at their foot.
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
// Smaller height differences are no edge (m).
const float EDGE = 0.03;
// Width of the rounded band along a free edge and the cushion overhang (m).
const float BEVEL = 0.05;
const float OVERHANG = 0.04;

varying vec3 v_world;
varying vec2 v_local;   // position inside the column 0..1
varying vec4 v_drop;    // how far each neighbour (-x, +x, -z, +z) is lower, in m
varying vec4 v_rise;    // how far each neighbour is higher, in m
varying float v_wall;   // -1 on tops, 0 foot .. 1 top on walls
varying float v_wall_h; // wall height in m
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
	// Tops of the four neighbours (-x, +x, -z, +z) and how far each lies
	// below / above this column in m. Ground jumps (building walls) count
	// as no edge.
	vec4 ntop;
	vec4 nbase;
	vec2 nbs[4] = vec2[](vec2(-1.0, 0.0), vec2(1.0, 0.0), vec2(0.0, -1.0), vec2(0.0, 1.0));
	for (int k = 0; k < 4; k++) {
		float b;
		ntop[k] = top_at(clamp(c + nbs[k], vec2(0.0), vec2(cells - 1.0)), b);
		nbase[k] = b;
	}
	vec4 jump = step(vec4(MAX_JUMP), abs(nbase - vec4(base)));
	v_drop = max(vec4(top) - ntop, vec4(0.0)) * (1.0 - jump);
	v_rise = max(ntop - vec4(top), vec4(0.0)) * (1.0 - jump);
	int side = int(UV2.x + 0.5);
	float y = top;
	bool upper = side == 0 || UV2.y > 0.5;
	if (!upper) {
		// Wall foot: down to the neighbour's top (or the own ground at jumps).
		float nt = ntop[side - 1];
		y = jump[side - 1] > 0.5 ? base : min(nt, top);
	}
	v_wall = side == 0 ? -1.0 : UV2.y;
	v_wall_h = side == 0 ? 0.0 : max(top - min(ntop[max(side - 1, 0)], top), 0.001);
	// Columns without snow collapse into the ground.
	if (own <= 0.0 || !ready) {
		y = base - 0.05;
	}
	// Cushion overhang: upper corners lean out over edges that drop.
	vec2 corner = VERTEX.xz - c;
	vec2 lean = vec2(0.0);
	if (upper) {
		float ov = OVERHANG / cell;
		lean.x = corner.x > 0.5 ? step(EDGE, v_drop.y) * ov : -step(EDGE, v_drop.x) * ov;
		lean.y = corner.y > 0.5 ? step(EDGE, v_drop.w) * ov : -step(EDGE, v_drop.z) * ov;
	}
	vec2 g = VERTEX.xz + lean;
	vec3 p = vec3(origin.x + g.x * cell, y, origin.y + g.y * cell);
	VERTEX = p;
	v_world = p;
	// Position inside the column 0..1 (before the overhang).
	v_local = corner;
}

void fragment() {
	if (v_level <= 0.0) {
		discard;
	}
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float ao = 1.0;
	if (v_wall < 0.0) {
		// Flat top: equal neighbours give one plane. Only edges that drop get a
		// 45° rounding in the outer BEVEL band; next to a higher neighbour a soft
		// contact shadow.
		float b = BEVEL / cell;
		vec4 near = vec4(v_local.x, 1.0 - v_local.x, v_local.y, 1.0 - v_local.y);
		vec4 drop = step(vec4(EDGE), v_drop);
		vec4 bend = drop * (1.0 - smoothstep(vec4(0.0), vec4(b), near));
		vec2 tilt = vec2(bend.y - bend.x, bend.w - bend.z);
		n = normalize(vec3(tilt.x, 1.0, tilt.y));
		vec4 rise = step(vec4(EDGE), v_rise);
		vec4 shade = rise * (1.0 - smoothstep(vec4(0.0), vec4(0.3), near));
		ao = 1.0 - 0.3 * max(max(shade.x, shade.y), max(shade.z, shade.w));
	} else {
		// Wall: the top BEVEL turns up into the rounding, the foot is shaded.
		float from_top = (1.0 - v_wall) * v_wall_h;
		float round_up = 1.0 - smoothstep(0.0, BEVEL, from_top);
		n = normalize(n + vec3(0.0, round_up * 1.2, 0.0));
		ao = mix(0.7, 1.0, smoothstep(0.0, 0.6, v_wall));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 col = SNOW_WHITE * mix(0.92, 1.0, clamp(v_level / LAYERS, 0.0, 1.0));
	col *= mix(1.0, 0.55, snow_trail(v_world)) * ao;
	ALBEDO = col;
	EMISSION = col * SNOW_FILL;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
