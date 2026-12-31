shader_type spatial;
render_mode cull_back;
// Screens and instruments that move (LivePicture). The picture gives everything that stands still;
// what moves is wiped out and drawn anew. All places are pixels of the picture.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 canvas = vec2(1024.0, 512.0);
uniform int kind = 0;
uniform float energy = 0.9;
// Power of the reactor, 0 to 1.
uniform float power = 1.0;

const vec3 FACE = vec3(0.846, 0.767, 0.604);
const vec3 INK = vec3(0.034, 0.024, 0.020);
const vec3 SCREEN = vec3(0.015, 0.026, 0.024);
const vec3 DIM = vec3(0.035, 0.060, 0.056);
const vec3 TEAL = vec3(0.32, 0.88, 0.64);
const vec3 YELLOW = vec3(0.92, 0.72, 0.13);
const vec3 AMBER = vec3(0.90, 0.40, 0.08);
const vec3 RED = vec3(0.85, 0.08, 0.04);
const vec3 GREEN = vec3(0.16, 0.72, 0.22);

// Every piece runs on its own.
varying flat float v_seed;

void vertex() {
	v_seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.1373, 0.2719)));
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030) + v_seed * 0.37);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

// Another value every few seconds, for each cell at its own time.
float turning(vec2 cell, float every) {
	return hash(cell + 3.0 + mod(floor(TIME / every + hash(cell) * 17.0), 89.0) * vec2(5.0, 11.0));
}

float disc(vec2 p, vec2 mid, float r, float soft) {
	return 1.0 - smoothstep(r - soft, r + soft, length(p - mid));
}

float line(vec2 p, vec2 a, vec2 b, float wide, float soft) {
	vec2 d = b - a;
	float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	return 1.0 - smoothstep(wide - soft, wide + soft, length(p - a - d * t));
}

// Box from its top left and its size.
float box(vec2 p, vec2 from, vec2 size, float soft) {
	vec2 d = abs(p - from - size * 0.5) - size * 0.5;
	return 1.0 - smoothstep(-soft, soft, max(d.x, d.y));
}

float frame(vec2 p, vec2 from, vec2 size, float wide, float soft) {
	return box(p, from, size, soft) * (1.0 - box(p, from + wide, size - 2.0 * wide, soft));
}

// Slow wandering between 0 and 1.
float sway(float k, float pace) {
	float t = TIME * pace + v_seed * 50.0 + k * 7.0;
	return 0.5 + 0.28 * sin(t) + 0.15 * sin(t * 2.3 + k) + 0.07 * sin(t * 5.1 + k * 3.0);
}

float figure(vec2 p, int n) {
	const int BARS[10] = int[](119, 36, 93, 109, 46, 107, 123, 37, 127, 111);
	int b = BARS[n];
	float on = float(b & 1) * box(p, vec2(0.2, 0.0), vec2(0.6, 0.12), 0.01);
	on += float((b >> 1) & 1) * box(p, vec2(0.06, 0.1), vec2(0.17, 0.36), 0.01);
	on += float((b >> 2) & 1) * box(p, vec2(0.77, 0.1), vec2(0.17, 0.36), 0.01);
	on += float((b >> 3) & 1) * box(p, vec2(0.2, 0.44), vec2(0.6, 0.12), 0.01);
	on += float((b >> 4) & 1) * box(p, vec2(0.06, 0.54), vec2(0.17, 0.36), 0.01);
	on += float((b >> 5) & 1) * box(p, vec2(0.77, 0.54), vec2(0.17, 0.36), 0.01);
	on += float((b >> 6) & 1) * box(p, vec2(0.2, 0.88), vec2(0.6, 0.12), 0.01);
	return min(on, 1.0);
}

// Three figures of [value] from their top left; size: one figure, gaps of a quarter between them.
float number(vec2 p, vec2 from, vec2 size, float value) {
	vec2 q = (p - from) / size;
	q.x /= 1.25;
	int place = int(floor(q.x));
	if (place < 0 || place > 2 || q.y < 0.0 || q.y > 1.0) {
		return 0.0;
	}
	int n = int(max(value, 0.0) / (place == 0 ? 100.0 : (place == 1 ? 10.0 : 1.0))) % 10;
	return figure(vec2(fract(q.x) * 1.25, q.y), n);
}

// Round gauge: wipes the printed hand and sets a new one; at: 0 to 1 over the scale.
vec3 gauge(vec3 tone, vec2 p, vec2 mid, float r, float at, float soft) {
	vec2 q = p - mid;
	tone = mix(tone, FACE, disc(p, mid, r * 0.96, soft));
	float turn = atan(q.x, -q.y) / 0.4712;
	float far = abs(fract(turn + 0.5) - 0.5) * 0.4712 * length(q);
	float tick = (1.0 - smoothstep(r * 0.02 - soft, r * 0.02 + soft, far)) * step(abs(turn), 5.4);
	tone = mix(tone, INK, tick * step(r * 0.77, length(q)) * step(length(q), r * 0.92));
	float a = mix(-2.356, 2.356, clamp(at, 0.0, 1.0));
	tone = mix(tone, INK, line(p, mid, mid + vec2(sin(a), -cos(a)) * r * 0.85, r * 0.035, soft));
	return mix(tone, INK, disc(p, mid, r * 0.15, soft));
}

vec3 dials(vec3 tone, vec2 p, float soft) {
	for (int i = 0; i < 3; i++) {
		float at = power * (0.62 + 0.1 * float(i)) + 0.16 * (sway(float(i), 0.7) - 0.5);
		tone = gauge(tone, p, vec2(190.0 + 322.0 * float(i), 200.0), 102.0, at, soft);
	}
	vec2 cell = vec2(floor((p.x - 70.0) / 80.0), 0.0);
	if (cell.x >= 0.0 && cell.x < 11.0) {
		float h = turning(cell, 6.0);
		vec3 lamp = h < 0.35 ? vec3(0.115, 0.13, 0.095) : (h < 0.75 ? TEAL : (h < 0.92 ? YELLOW : AMBER));
		tone = mix(tone, lamp, disc(p, vec2(110.0 + 80.0 * cell.x, 418.0), 17.0, soft));
	}
	return tone;
}

vec3 bars(vec3 tone, vec2 p, float soft) {
	tone = mix(tone, SCREEN, box(p, vec2(76.0, 80.0), vec2(872.0, 355.0), soft));
	vec2 cell = floor((p - vec2(99.0, 118.5)) / vec2(82.0, 27.0));
	if (cell.x < 0.0 || cell.x > 9.0 || cell.y < 0.0 || cell.y > 10.0) {
		return tone;
	}
	float high = 11.0 * clamp(power * (0.45 + 0.35 * hash(vec2(cell.x, 2.0))) + 0.35 * sway(cell.x, 1.3) - 0.05, 0.05, 1.0);
	vec3 lamp = 11.0 - cell.y > high ? DIM : (high > 9.5 ? AMBER : TEAL);
	return mix(tone, lamp, box(p, vec2(112.0, 122.0) + cell * vec2(82.0, 27.0), vec2(56.0, 20.0), soft));
}

vec3 curves(vec3 tone, vec2 p, float soft) {
	float inside = box(p, vec2(76.0, 76.0), vec2(872.0, 360.0), soft);
	vec2 net = abs(fract((p - vec2(130.0, 110.0)) / vec2(74.0, 48.0) + vec2(TIME * 0.12 + 0.5, 0.5)) - 0.5) * vec2(74.0, 48.0);
	tone = mix(tone, mix(SCREEN, DIM, 1.0 - smoothstep(0.8, 0.8 + 2.0 * soft, min(net.x, net.y))), inside);
	float x = p.x / 74.0 + TIME * 0.12;
	for (int i = 0; i < 3; i++) {
		float k = float(i) * 5.0 + v_seed * 30.0;
		float s = x + k;
		float y = 170.0 + 95.0 * float(i) - 45.0 * (power - 0.5) - 30.0 * sin(s * 0.9) - 16.0 * sin(s * 2.1 + k) - 5.0 * sin(s * 6.3);
		float slope = (30.0 * 0.9 * cos(s * 0.9) + 16.0 * 2.1 * cos(s * 2.1 + k) + 31.0 * cos(s * 6.3)) / 74.0;
		float away = abs(p.y - y) / sqrt(1.0 + slope * slope);
		vec3 lamp = i == 0 ? TEAL : (i == 1 ? YELLOW : AMBER);
		tone = mix(tone, lamp, (1.0 - smoothstep(2.5 - soft, 2.5 + soft, away)) * inside);
	}
	return tone;
}

vec3 keys(vec3 tone, vec2 p, float soft) {
	vec2 cell = floor((p - vec2(56.0, 53.0)) / vec2(91.0, 100.0));
	if (cell.x < 0.0 || cell.x > 9.0 || cell.y < 0.0 || cell.y > 3.0) {
		return tone;
	}
	vec2 mid = vec2(118.0, 78.5) + cell * vec2(91.0, 100.0);
	bool on = turning(cell, 5.0) > 0.42;
	tone = mix(tone, on ? vec3(1.0, 0.86, 0.42) : INK * 4.0, disc(p, mid, 7.0, soft));
	return tone + (on ? vec3(0.30, 0.20, 0.05) * (1.0 - smoothstep(4.0, 26.0, length(p - mid))) : vec3(0.0));
}

vec3 pulse(vec3 tone, vec2 p, float soft) {
	tone = gauge(tone, p, vec2(210.0, 256.0), 124.0, power * 0.66 + 0.14 * (sway(1.0, 0.8) - 0.5), soft);
	float inside = box(p, vec2(436.0, 76.0), vec2(508.0, 178.0), soft);
	float t = fract((p.x - 436.0) / 160.0 - TIME * (0.25 + 0.35 * power)) - 0.45;
	float beat = 62.0 * exp(-t * t * 260.0) - 26.0 * exp(-(t - 0.13) * (t - 0.13) * 420.0);
	float steep = abs(dFdx(beat)) + abs(dFdy(beat));
	float on = 1.0 - smoothstep(2.5, 3.5 + soft + steep, abs(p.y - 175.0 + beat * power));
	return mix(tone, mix(SCREEN, TEAL, on), inside);
}

// The crane goes round: 0 down in the rack, 1 all the way up; shut while it carries something.
void crane(out float up, out bool shut) {
	float t = fract(TIME / 24.0 + v_seed);
	up = smoothstep(0.05, 0.25, t) * (1.0 - smoothstep(0.40, 0.55, t)) + smoothstep(0.65, 0.8, t) * (1.0 - smoothstep(0.85, 1.0, t));
	shut = t > 0.03 && t < 0.58;
}

vec3 grab(vec3 tone, vec2 p, float soft) {
	float up;
	bool shut;
	crane(up, shut);
	tone = mix(tone, SCREEN, box(p, vec2(220.0, 18.0), vec2(230.0, 538.0), soft));
	float y = 150.0 - 75.0 * up;
	float w = shut ? 44.0 : 60.0;
	vec2 q = vec2(abs(p.x - 330.0), p.y - y);
	float rod = 209.0 + (shut ? y - 30.0 : 120.0);
	tone = mix(tone, TEAL * 0.35, frame(p, vec2(286.0, rod), vec2(88.0, 170.0), 4.0, soft));
	tone = mix(tone, TEAL * 0.3, box(p, vec2(290.0, rod + 14.0), vec2(80.0, 142.0), soft) * step(abs(fract((p.x - 290.0) / 20.0) - 0.5), 0.09));
	float hook = line(p, vec2(330.0, 20.0), vec2(330.0, y - 24.0), 2.5, soft);
	hook = max(hook, frame(p, vec2(264.0, y - 26.0), vec2(132.0, 68.0), 4.0, soft));
	hook = max(hook, line(q, vec2(50.0, 44.0), vec2(w + 24.0, 112.0), 4.0, soft));
	hook = max(hook, line(q, vec2(w + 24.0, 112.0), vec2(w, 178.0), 4.0, soft));
	tone = mix(tone, TEAL, hook);
	int row = int(floor((p.y - 91.0) / 106.0));
	if (row < 0 || row > 3) {
		return tone;
	}
	float top = 91.0 + 106.0 * float(row);
	float value = row == 0 ? up : (row == 1 ? (shut ? 0.82 : 0.06) : sway(float(row), 0.5));
	vec3 lamp = row == 1 && shut ? YELLOW : TEAL;
	tone = mix(tone, lamp, disc(p, vec2(644.0, top + 40.0), 9.0, soft) * (row == 1 && !shut ? 0.2 : 1.0));
	tone = mix(tone, DIM * 1.6, box(p, vec2(680.0, top + 32.0), vec2(150.0, 16.0), soft));
	tone = mix(tone, lamp, box(p, vec2(680.0, top + 32.0), vec2(150.0 * clamp(value, 0.02, 1.0), 16.0), soft));
	return mix(tone, lamp, number(p, vec2(850.0, top + 22.0), vec2(24.0, 38.0), value * 400.0));
}

vec3 height(vec3 tone, vec2 p, float soft) {
	float up;
	bool shut;
	crane(up, shut);
	float top = mix(490.0, 80.0, up);
	float seg = step(0.16, fract(p.y / 14.0));
	tone = mix(tone, mix(TEAL, YELLOW, float(shut)) * 0.8, box(p, vec2(162.0, top), vec2(60.0, 504.0 - top), soft) * seg);
	tone = mix(tone, TEAL, number(p, vec2(600.0, 144.0), vec2(36.0, 54.0), up * 145.0));
	tone = mix(tone, TEAL * 0.6, box(p, vec2(760.0, 148.0), vec2(90.0 * fract(TIME * 0.5), 6.0), soft) + box(p, vec2(760.0, 190.0), vec2(90.0 * up, 6.0), soft));
	float y = mix(400.0, 236.0, up);
	tone = mix(tone, TEAL, line(p, vec2(680.0, 214.0), vec2(680.0, y), 2.5, soft));
	tone = mix(tone, TEAL, box(p, vec2(662.0, y), vec2(36.0, 16.0), soft));
	if (shut) {
		tone = mix(tone, YELLOW, box(p, vec2(670.0, y + 20.0), vec2(20.0, 66.0), soft));
	}
	return tone;
}

vec3 plan(vec3 tone, vec2 p, float soft) {
	vec2 rack = floor((p - vec2(80.0, 155.5)) / 33.5);
	if (rack.x >= 0.0 && rack.x < 6.0 && rack.y >= 0.0 && rack.y < 8.0) {
		float h = hash(rack + 7.0);
		vec3 lamp = h < 0.45 ? AMBER * 0.8 : YELLOW * 0.7;
		tone = mix(tone, lamp, step(h, 0.72) * box(p, vec2(87.5, 163.5) + rack * 33.5, vec2(18.0), soft));
	}
	vec2 core = floor((p - vec2(527.0, 227.0)) / vec2(25.2, 25.0));
	if (core.x >= 0.0 && core.x < 5.0 && core.y >= 0.0 && core.y < 5.0 && !(abs(core.x - 2.0) > 1.0 && abs(core.y - 2.0) > 1.0)) {
		float heat = (0.25 + 0.75 * power) * (0.75 + 0.25 * sin(TIME * 1.4 + hash(core) * 6.3));
		tone = mix(tone, mix(DIM, TEAL, heat), box(p, vec2(532.0, 232.0) + core * vec2(25.2, 25.0), vec2(15.0, 14.0), soft));
	}
	vec2 fresh = floor((p - vec2(847.0, 255.0)) / 33.6);
	if (fresh.x >= 0.0 && fresh.x < 4.0 && fresh.y >= 0.0 && fresh.y < 2.0) {
		tone = mix(tone, GREEN, step(hash(fresh + 40.0), 0.7) * box(p, vec2(855.0, 263.0) + fresh * 33.6, vec2(17.0), soft));
	}
	// The crane rides between rack and core.
	float t = TIME / 24.0 + v_seed;
	float round_no = mod(floor(t), 89.0);
	vec2 from = vec2(96.5, 172.5) + 33.5 * floor(vec2(hash(vec2(round_no, 1.0)) * 6.0, hash(vec2(round_no, 2.0)) * 8.0));
	vec2 to = vec2(589.0, 289.0) + vec2(25.2, 25.0) * floor(vec2(hash(vec2(round_no, 3.0)), hash(vec2(round_no, 4.0))) * 3.0 - 1.0);
	t = fract(t);
	vec2 at = mix(from, to, smoothstep(0.2, 0.45, t) * (1.0 - smoothstep(0.65, 0.9, t)));
	float cross_line = max(1.0 - smoothstep(1.0, 1.0 + 2.0 * soft, abs(p.x - at.x)), 1.0 - smoothstep(1.0, 1.0 + 2.0 * soft, abs(p.y - at.y)));
	tone += TEAL * 0.22 * cross_line * box(p, vec2(20.0, 20.0), vec2(984.0, 536.0), soft);
	return mix(tone, vec3(1.0), frame(p, at - 17.0, vec2(34.0), 4.0, soft) * step(0.3, fract(TIME * 1.5)));
}

// Door of a switch cabinet, 512 x 512: a screen over three rows of lamps.
vec3 cabinet(vec3 tone, vec2 p, float soft) {
	float x = p.x / 60.0 + TIME * 0.4 + v_seed * 30.0;
	float y = 128.0 - 26.0 * power * (sin(x) + 0.5 * sin(x * 2.7 + v_seed * 9.0) + 0.2 * sin(x * 7.0));
	float on = 1.0 - smoothstep(2.0, 5.0 + soft, abs(p.y - y));
	tone = mix(tone, TEAL, on * box(p, vec2(48.0, 52.0), vec2(270.0, 152.0), soft));
	for (int i = 0; i < 2; i++) {
		float value = 380.0 * power * (0.9 + 0.1 * sway(float(i), 0.6)) + 20.0 * float(i);
		tone = mix(tone, i == 0 ? YELLOW : TEAL, number(p, vec2(350.0, 66.0 + 74.0 * float(i)), vec2(30.0, 50.0), value));
	}
	vec2 cell = floor((p - vec2(40.0, 268.0)) / vec2(54.0, 72.0));
	if (cell.x >= 0.0 && cell.x < 8.0 && cell.y >= 0.0 && cell.y < 3.0) {
		float h = turning(cell, 7.0);
		vec3 lamp = h < 0.3 ? vec3(0.03) : (h < 0.72 ? GREEN : (h < 0.93 ? YELLOW : RED));
		tone = mix(tone, lamp, disc(p, vec2(67.0, 290.0) + cell * vec2(54.0, 72.0), 13.0, soft));
	}
	return tone;
}

// Small display on a machine, 512 x 432: figure, bar and lamp.
vec3 machine(vec3 tone, vec2 p, float soft) {
	float value = clamp(0.55 + 0.35 * (sway(2.0, 0.09) - 0.5), 0.0, 1.0);
	tone = mix(tone, TEAL, number(p, vec2(96.0, 110.0), vec2(80.0, 130.0), value * 160.0));
	float seg = step(0.2, fract((p.x - 60.0) / 28.0));
	tone = mix(tone, DIM * 1.5, box(p, vec2(60.0, 306.0), vec2(392.0, 40.0), soft) * seg);
	float full = floor(value * 14.0) * 28.0;
	tone = mix(tone, p.x > 340.0 ? AMBER : TEAL, box(p, vec2(60.0, 306.0), vec2(full, 40.0), soft) * seg);
	return mix(tone, GREEN, disc(p, vec2(436.0, 66.0), 13.0, soft) * (0.35 + 0.65 * step(0.4, fract(TIME * 0.8 + v_seed))));
}

// Flow picture of the works: pulses run along the printed pipes and wires, the turbine shimmers,
// the windows of the town change.
vec3 flow(vec3 tone, vec2 p) {
	// From and to of each piece of pipe, in the direction of the flow; the last ones are wires.
	const int PIPES = 20;
	const int WIRES = 14;
	const vec4 WAYS[PIPES] = vec4[](vec4(366.0, 208.0, 651.0, 208.0), vec4(651.0, 340.0, 519.0, 340.0), vec4(519.0, 340.0, 519.0, 311.0), vec4(519.0, 311.0, 366.0, 311.0), vec4(684.0, 121.0, 684.0, 69.0), vec4(684.0, 69.0, 962.0, 69.0), vec4(962.0, 69.0, 962.0, 172.0), vec4(1134.0, 417.0, 684.0, 417.0), vec4(684.0, 417.0, 684.0, 388.0), vec4(1459.0, 373.0, 1719.0, 373.0), vec4(1719.0, 373.0, 1719.0, 300.0), vec4(1719.0, 300.0, 1891.0, 300.0), vec4(1810.0, 453.0, 1459.0, 453.0), vec4(1459.0, 453.0, 1459.0, 424.0), vec4(1635.0, 190.0, 1712.0, 190.0), vec4(1712.0, 190.0, 1712.0, 48.0), vec4(1712.0, 48.0, 2147.0, 48.0), vec4(2147.0, 48.0, 2147.0, 150.0), vec4(2147.0, 150.0, 2213.0, 150.0), vec4(2213.0, 150.0, 2480.0, 172.0));
	const float STARTS[PIPES] = float[](0.0, 0.0, 132.0, 161.0, 0.0, 51.0, 329.0, 0.0, 450.0, 0.0, 260.0, 333.0, 0.0, 351.0, 0.0, 77.0, 219.0, 655.0, 757.0, 823.0);
	float bright = smoothstep(0.12, 0.35, max(tone.r, max(tone.g, tone.b)));
	float shine = 0.0;
	float pipe = 0.0;
	for (int i = 0; i < PIPES; i++) {
		vec2 way = WAYS[i].zw - WAYS[i].xy;
		float far = length(way);
		float at = clamp(dot(p - WAYS[i].xy, way) / (far * far), 0.0, 1.0);
		if (distance(p, WAYS[i].xy + way * at) < 15.0) {
			pipe = 1.0;
			bool wire = i >= WIRES;
			float run = (STARTS[i] + at * far) / (wire ? 190.0 : 110.0) - TIME * (wire ? 2.2 : 0.9);
			shine = max(shine, smoothstep(0.55, 0.95, abs(fract(run) - 0.5) * 2.0));
		}
	}
	float runs = smoothstep(0.02, 0.15, power);
	tone *= mix(1.0, mix(0.45, 1.9, shine), bright * runs * pipe);
	// Blades of the turbine, one after the other
	float blades = box(p, vec2(945.0, 100.0), vec2(330.0, 245.0), 2.0) * bright;
	tone *= 1.0 + 0.6 * runs * blades * smoothstep(0.6, 1.0, sin(p.x * 0.019 - TIME * 5.0));
	// Lights of the generator and of the town
	vec2 lamp = floor(vec2((p.x - 1475.0) / 45.0, 0.0));
	if (lamp.x >= 0.0 && lamp.x < 3.0 && abs(p.y - 221.0) < 20.0) {
		float glow = 0.55 + 0.75 * runs * step(0.4, fract(TIME * 0.7 - lamp.x * 0.33));
		tone *= mix(1.0, glow, smoothstep(0.25, 0.5, tone.r));
	}
	vec2 window = floor((p - vec2(2399.0, 316.0)) / vec2(35.5, 28.0));
	if (window.x >= 0.0 && window.y >= 0.0 && turning(window, 7.0) > 0.7) {
		tone = mix(tone, DIM, smoothstep(0.3, 0.4, tone.r));
	}
	return tone;
}

void fragment() {
	vec2 p = UV * canvas;
	float soft = clamp(length(fwidth(p)) * 0.5, 0.5, 40.0);
	vec3 printed = texture(picture, UV).rgb;
	vec3 tone = printed;
	if (kind == 1) {
		tone = dials(tone, p, soft);
	} else if (kind == 2) {
		tone = bars(tone, p, soft);
	} else if (kind == 3) {
		tone = curves(tone, p, soft);
	} else if (kind == 4) {
		tone = keys(tone, p, soft);
	} else if (kind == 5) {
		tone = pulse(tone, p, soft);
	} else if (kind == 6) {
		tone = grab(tone, p, soft);
	} else if (kind == 7) {
		tone = height(tone, p, soft);
	} else if (kind == 8) {
		tone = plan(tone, p, soft);
	} else if (kind == 9) {
		tone = cabinet(tone, p, soft);
	} else if (kind == 10) {
		tone = machine(tone, p, soft);
	} else if (kind == 11) {
		tone = flow(tone, p);
	}
	ALBEDO = tone;
	// The door of a cabinet is painted metal: only its screen and lamps shine.
	bool metal = kind == 9 && printed.g > 0.06 && distance(tone, printed) < 0.02;
	EMISSION = tone * energy * (metal ? 0.15 : 1.0);
	ROUGHNESS = 0.75;
}
