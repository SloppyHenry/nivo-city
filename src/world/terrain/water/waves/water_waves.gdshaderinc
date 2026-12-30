// Waves made by movement ([WaveField]) and rain rings, read by the water surface.
// wave_area: x, z of the field corner, size in m, level of its water.
// wave_info: x = field on, y = rain 0..1, z = texel size in m.

global uniform sampler2D wave_map : filter_linear, repeat_disable;
global uniform vec4 wave_area;
global uniform vec4 wave_info;
// Hulls as they are drawn now, one per column ([WaveHull] holes): (x, z, half length, half beam)
// and (bow x, z, level, length of the point).
global uniform mat4 wave_hulls;
global uniform mat4 wave_bows;

// Height of the field turned into slope; slopes are bent softly towards WAVE_TOP so a steep
// ring never tilts the normal so far that the reflection sits at its limit everywhere.
const float WAVE_GAIN = 2.5;
const float WAVE_TOP = 0.42;
const float HULL_MARGIN = 0.08;
// Rain: cell size in m, rings per cell and second, ring life, distance where they fade (m).
const float RAIN_CELL = 0.55;
const float RAIN_RATE = 0.7;
const float RAIN_FAR = 45.0;

float wave_hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.37, 289.11))) * 47453.5453);
}

// World slope (dh/dx, dh/dz) and foam of the field at `w` (world); zero outside the field,
// on water of another level and with the field at rest. Soft towards the field edge.
vec3 field_wave(vec3 w) {
	if (wave_info.x < 0.5) {
		return vec3(0.0);
	}
	vec2 uv = (w.xz - wave_area.xy) / wave_area.z;
	vec2 e = min(uv, 1.0 - uv);
	float fade = smoothstep(0.0, 0.12, min(e.x, e.y));
	// The mesh lies TerrainMesh.SINK (0.25 m) below its level; the city water on it.
	float d = w.y - wave_area.w;
	fade *= smoothstep(-0.55, -0.4, d) * (1.0 - smoothstep(0.1, 0.25, d));
	if (fade <= 0.0) {
		return vec3(0.0);
	}
	// Slope of the field smoothed over 3x3 texels (display only), so single texels of a fresh
	// splash never marble the reflection.
	float px = 1.0 / float(textureSize(wave_map, 0).x);
	float hx = 0.0;
	float hz = 0.0;
	for (int i = -1; i <= 1; i++) {
		float o = float(i) * px;
		hx += textureLod(wave_map, uv + vec2(px, o), 0.0).r - textureLod(wave_map, uv + vec2(-px, o), 0.0).r;
		hz += textureLod(wave_map, uv + vec2(o, px), 0.0).r - textureLod(wave_map, uv + vec2(o, -px), 0.0).r;
	}
	hx /= 3.0;
	hz /= 3.0;
	float foam = textureLod(wave_map, uv, 0.0).b;
	vec2 s = vec2(hx, hz) / (2.0 * wave_info.z) * WAVE_GAIN;
	s *= WAVE_TOP / (WAVE_TOP + length(s));
	return vec3(s, foam) * fade;
}

// 0 where a boat's hull holds the water out (no water inside the boat), else 1. The hole has the
// hull's pointed waterline, HULL_MARGIN smaller ([WaveHull] cut_in, CUT_MARGIN), and lies where
// the boat is drawn in this very picture.
float field_held(vec3 w) {
	for (int i = 0; i < 4; i++) {
		vec4 c = wave_hulls[i];
		vec4 f = wave_bows[i];
		if (c.z <= 0.0 || abs(w.y - f.z) > 0.6) {
			continue;
		}
		vec2 o = w.xz - c.xy;
		float a = dot(o, f.xy);
		float t = clamp((c.z - a) / f.w, 0.0, 1.0);
		if (abs(a) < c.z - HULL_MARGIN && abs(dot(o, vec2(-f.y, f.x))) < c.w * t - HULL_MARGIN) {
			return 0.0;
		}
	}
	return 1.0;
}

// One layer of rain rings: world slope at p.
vec2 rain_layer(vec2 p, float rain, float seed) {
	vec2 cell = floor(p / RAIN_CELL);
	float h = wave_hash(cell + seed);
	if (h > rain) {
		return vec2(0.0);
	}
	float t = fract(TIME * RAIN_RATE + wave_hash(cell * 1.7 + seed));
	vec2 mid = (cell + 0.25 + 0.5 * vec2(wave_hash(cell + 3.1), wave_hash(cell + 5.7))) * RAIN_CELL;
	vec2 off = p - mid;
	float d = length(off);
	float r = t * RAIN_CELL * 0.24;
	float x = (d - r) / 0.022;
	float ring = x * exp(-x * x) * (1.0 - t) * (1.0 - t);
	return off / max(d, 0.001) * ring * 0.9;
}

// Fine rings of falling rain, two layers, only near the camera (`dist` in m).
vec2 rain_rings(vec2 p, float dist) {
	// Water under a roof (an including shader defines WATER_ROOFED) gets no rain rings.
#ifdef WATER_ROOFED
	return vec2(0.0);
#else
	float rain = wave_info.y;
	if (rain <= 0.01 || dist > RAIN_FAR) {
		return vec2(0.0);
	}
	float near = 1.0 - smoothstep(RAIN_FAR * 0.4, RAIN_FAR, dist);
	vec2 s = rain_layer(p, rain * 0.8, 0.0) + rain_layer(p + 0.27, rain * 0.6, 17.0);
	return s * near;
#endif
}

// Foam of splashes broken into flakes: a threshold on fine noise, never more than a quarter
// of the surface covered and thinning fast, so it never lies on the water like a sheet.
float foam_flakes(vec2 p, float foam) {
	if (foam <= 0.02) {
		return 0.0;
	}
	vec2 c = floor(p * 16.0);
	float n = wave_hash(c) * 0.6 + wave_hash(floor(p * 5.0) + 7.3) * 0.4;
	// Square: fresh foam covers up to a quarter, after 1 s (foam ~0.3) under a tenth, then gone.
	float cover = min(foam * foam * 0.3, 0.25);
	return n < cover ? 0.55 : 0.0;
}
