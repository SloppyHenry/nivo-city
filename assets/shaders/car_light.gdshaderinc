// Light of the cars near the camera on every surface: two beams ahead, tail lamps, indicators and
// blue light close to the car. Each surface adds it in its own color and relief, as with the light
// of the streets. The cars come every frame (CarLight, native/rust/src/car_light).
#include "res://assets/shaders/street_light.gdshaderinc"

global uniform sampler2D car_lights : filter_nearest, repeat_disable;
// Corner of the grid (x, z), cells per side (0 = off).
global uniform vec4 car_light_grid;

// As in Rust: edge of a cell (m), texels per row, before the cells, per cell and per car.
const float CL_CELL = 8.0;
const int CL_WIDTH = 64;
const int CL_HEAD = 4;
const int CL_CELL_TEXELS = 2;
const int CL_CAR_TEXELS = 6;
// Strength of the beams, tail lamps, indicators and blue light.
const float CL_BEAM = 1.9;
const float CL_TAIL = 1.5;
const float CL_BLINK = 0.7;
const float CL_BLUE = 3.4;
// Walls and cars face the lamps, the road only just: they need less.
const float CL_UPRIGHT = 0.34;
// Close to the lamps the light grows ever slower, so paint and walls keep their colors.
const float CL_SOFT = 0.8;
// Width of a beam (sideways per meter ahead), how far it points outwards (so that two beams are
// seen on the road) and the width of the weak light beside it.
const float CL_CONE = 0.17;
const float CL_OUT = 0.1;
const float CL_BESIDE = 0.85;
// The beam ends here (m), its mirror image on a wet road there.
const vec2 CL_REACH = vec2(8.0, 22.0);
const float CL_ROOF = 2.0;
// Small lamps light the road softly from the bumper and the middle of the car on (m).
const float CL_EDGE = 0.9;

vec4 cl_texel(int i) {
	return texelFetch(car_lights, ivec2(i % CL_WIDTH, i / CL_WIDTH), 0);
}

// Face with normal n towards the lamp at direction to (length 1). The road takes its share from
// the slope of its stones and grains.
float cl_facing(vec3 n, vec3 to, float flat_ground) {
	float d = dot(n, to);
	return mix(clamp(d * 1.2, 0.0, 1.0) + 0.04, clamp(d * 1.8 + 0.18, 0.0, 1.0), flat_ground);
}

// How bright the headlamp on the side s (-1, 1) is towards v (from the lamp: sideways, up, ahead).
float cl_beam(vec3 v, float s) {
	float side = v.x / v.z - s * CL_OUT;
	float up = v.y / v.z;
	float cone = exp(-side * side / (CL_CONE * CL_CONE));
	cone += 0.09 * exp(-side * side / (CL_BESIDE * CL_BESIDE));
	// Dipped: dark above, and the road right at the bumper stays dark.
	float cut = 1.0 - 0.94 * smoothstep(-0.015, 0.09, up);
	float low = max(-up - 0.1, 0.0) / 0.24;
	return cone * cut * exp(-low * low);
}

// What a car or a person standing in the beam leaves of the lamp at offset side from the middle.
// v: from the lamp to the place.
float cl_past(vec4 body, float side, vec3 v) {
	float behind = smoothstep(0.35, 0.9, v.z - body.x) * body.w;
	float x = side + v.x / v.z * body.x;
	float soft = 0.05 + 0.02 * (v.z - body.x);
	float inside = smoothstep(body.y - soft, body.y + soft, x);
	inside *= 1.0 - smoothstep(body.z - soft, body.z + soft, x);
	return 1.0 - behind * inside;
}

// Everything of one car at q (sideways, up, ahead of its middle), normal n and eye alike.
void cl_car(int at, vec3 q, vec3 n, vec3 eye, float rough, float gloss, inout StreetLight sum) {
	vec4 place = cl_texel(at);
	vec4 ends = cl_texel(at + 1);
	vec4 head = cl_texel(at + 2);
	vec4 signs = cl_texel(at + 3);
	float ground = smoothstep(0.3, 0.8, n.y);
	float amount = mix(CL_UPRIGHT, 1.0, ground);
	bool ahead = q.z > ends.z + 0.05;
	if (ahead && dot(head.rgb, vec3(1.0)) > 0.0) {
		vec4 first = cl_texel(at + 4);
		vec4 second = cl_texel(at + 5);
		for (float s = -1.0; s < 2.0; s += 2.0) {
			vec3 v = q - vec3(s * place.w, head.w, ends.z);
			float d = length(v);
			vec3 to = -v / d;
			float free = cl_past(first, s * place.w, v) * cl_past(second, s * place.w, v);
			float light = free * cl_beam(v, s) / (1.0 + 0.022 * d * d);
			light *= 1.0 - smoothstep(CL_REACH.x, CL_REACH.y, d);
			sum.spread += head.rgb * (light * amount * CL_BEAM * cl_facing(n, to, ground));
			if (gloss > 0.0) {
				float side = v.x / v.z;
				float seen = free * exp(-side * side * 1.6) * (1.0 - smoothstep(14.0, 26.0, d));
				sum.shine += head.rgb * (seen * sl_mirror(n, eye, to, rough) * gloss);
			}
		}
	}
	if (q.z < -ends.w && signs.w > 0.0) {
		vec3 red = cl_texel(0).rgb;
		for (float s = -1.0; s < 2.0; s += 2.0) {
			vec3 v = q - vec3(s * place.w, head.w + 0.1, -ends.w);
			float d = length(v);
			vec3 to = -v / d;
			float light = (1.0 - smoothstep(1.5, 4.5, d)) / (1.0 + d * d);
			light *= smoothstep(0.0, CL_EDGE, -v.z);
			sum.spread += red * (light * signs.w * CL_TAIL * amount * cl_facing(n, to, ground * 0.7));
			if (gloss > 0.0) {
				float seen = (1.0 - smoothstep(7.0, 14.0, d)) * signs.w;
				sum.shine += red * (seen * sl_mirror(n, eye, to, rough) * gloss);
			}
		}
	}
	float blink = q.x < 0.0 ? signs.x : signs.y;
	if (blink > 0.0 && (ahead || q.z < -ends.w)) {
		float end = ahead ? ends.z : -ends.w;
		vec3 v = q - vec3(sign(q.x) * (place.w + 0.12), head.w, end);
		float d = length(v);
		float light = (1.0 - smoothstep(1.5, 4.0, d)) / (1.0 + d * d);
		light *= smoothstep(0.0, CL_EDGE, abs(v.z)) * smoothstep(0.0, CL_EDGE, abs(q.x));
		vec3 orange = cl_texel(1).rgb;
		sum.spread += orange * (light * CL_BLINK * amount * cl_facing(n, -v / d, ground * 0.7));
		if (gloss > 0.0) {
			float seen = 0.6 * (1.0 - smoothstep(6.0, 12.0, d));
			sum.shine += orange * (seen * sl_mirror(n, eye, -v / d, rough) * gloss);
		}
	}
	if (signs.z > 0.0) {
		vec3 v = q - vec3(0.0, CL_ROOF, 0.0);
		float d = length(v);
		// Two beams turning on the roof.
		float turn = cos(atan(v.x, v.z) - (signs.z - 1.0) * TAU);
		// Draft to choose from: a wide glow, or two clear narrow beams (w).
		float wide = 0.12 + pow(abs(turn), 10.0);
		float light = mix(wide, 0.03 + 2.2 * pow(abs(turn), 70.0), car_light_grid.w);
		light *= (1.0 - smoothstep(5.0, 12.0, d)) / (1.0 + 0.06 * d * d);
		vec3 blue = cl_texel(2).rgb;
		sum.spread += blue * (light * CL_BLUE * amount * cl_facing(n, -v / d, ground));
		if (gloss > 0.0) {
			sum.shine += blue * (light * sl_mirror(n, eye, -v / d, rough) * gloss);
		}
	}
}

// Light of all cars at p (world) on a face with normal n, seen from direction eye. rough: 0..1 of
// a wet surface; gloss 0 = nothing is mirrored.
StreetLight car_light(vec3 p, vec3 n, vec3 eye, float rough, float gloss) {
	StreetLight sum;
	sum.spread = vec3(0.0);
	sum.shine = vec3(0.0);
	int size = int(car_light_grid.z);
	vec2 in_grid = (p.xz - car_light_grid.xy) / CL_CELL;
	ivec2 cell = ivec2(floor(in_grid));
	if (size == 0 || cell.x < 0 || cell.y < 0 || cell.x >= size || cell.y >= size) {
		return sum;
	}
	int from = CL_HEAD + (cell.y * size + cell.x) * CL_CELL_TEXELS;
	int first = CL_HEAD + size * size * CL_CELL_TEXELS;
	for (int i = 0; i < CL_CELL_TEXELS * 4; i++) {
		float nr = cl_texel(from + i / 4)[i % 4];
		if (nr < 0.5) {
			break;
		}
		int at = first + (int(nr) - 1) * CL_CAR_TEXELS;
		vec3 off = p - cl_texel(at).xyz;
		if (abs(off.y) > 6.0) {
			continue;
		}
		vec2 face = cl_texel(at + 1).xy;
		// Sideways to the right of the car, up, ahead.
		vec3 right = vec3(-face.y, 0.0, face.x);
		vec3 front = vec3(face.x, 0.0, face.y);
		mat3 turned = mat3(vec3(right.x, 0.0, front.x), vec3(0.0, 1.0, 0.0), vec3(right.z, 0.0, front.z));
		cl_car(at, turned * off, turned * n, turned * eye, rough, gloss, sum);
	}
	// Soft towards the edge of the grid, which moves with the camera.
	vec2 rim = min(in_grid, float(size) - in_grid);
	float fade = smoothstep(0.0, 2.0, min(rim.x, rim.y));
	float most = max(sum.spread.r, max(sum.spread.g, sum.spread.b));
	sum.spread *= fade / (1.0 + most * CL_SOFT);
	sum.shine *= fade;
	return sum;
}

// A road is never quite dry at night: lamps draw long streaks only when it rains.
float cl_gloss(float wet) {
	return wet * mix(0.12, 1.0, smoothstep(0.86, 1.0, wet));
}
