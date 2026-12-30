shader_type spatial;
render_mode cull_back;
// Living instruments of the control room (WorksBoard), all fields in one mesh. COLOR.r: kind / 16,
// COLOR.g: seed; UV: place in the field, from its top left; UV2: columns and rows of the field.

// Power of the reactor, 0 to 1.
uniform float power = 1.0;
// How deep the rods stand in the core, 0 to 1.
uniform float rods = 0.5;
// Light of the room, 0 to 1.
uniform float lamps = 1.0;
// 1 while the alarm is on.
uniform float alarm = 0.0;

const vec3 CREAM = vec3(0.80, 0.70, 0.50);
const vec3 INK = vec3(0.03, 0.03, 0.03);
const vec3 RED = vec3(0.95, 0.10, 0.05);
const vec3 AMBER = vec3(1.0, 0.48, 0.08);
const vec3 GREEN = vec3(0.22, 0.85, 0.30);
const vec3 WHITE = vec3(1.0, 0.88, 0.66);
const vec3 BLUE = vec3(0.18, 0.48, 0.95);

varying flat int v_kind;
varying flat float v_seed;
varying flat vec2 v_cells;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030) + v_seed * 0.37);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

// Same as hash, but another value every few seconds, for each cell at its own time. Also gives how
// long the value has been there (s).
float turning(vec2 cell, float h, float every, out float age) {
	float t = TIME / every + h * 17.0;
	age = fract(t) * every;
	return hash(cell + 3.0 + mod(floor(t), 89.0) * vec2(5.0, 11.0));
}

float blink(float shift) {
	return step(0.45, fract(TIME * 1.1 + shift * 0.25));
}

// 1 inside the round of radius r, soft over one pixel.
float disc(vec2 p, float r, float soft) {
	return 1.0 - smoothstep(r - soft, r + soft, length(p));
}

float line(vec2 p, vec2 a, vec2 b, float wide, float soft) {
	vec2 d = b - a;
	float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	return 1.0 - smoothstep(wide - soft, wide + soft, length(p - a - d * t));
}

float box(vec2 p, vec2 mid, vec2 half_size) {
	vec2 d = abs(p - mid) - half_size;
	return step(max(d.x, d.y), 0.0);
}

// A figure of seven bars, p from its top left (0 to 1).
float figure(vec2 p, int n) {
	const int BARS[10] = int[](119, 36, 93, 109, 46, 107, 123, 37, 127, 111);
	int b = BARS[n];
	float on = float(b & 1) * box(p, vec2(0.5, 0.08), vec2(0.30, 0.06));
	on += float((b >> 1) & 1) * box(p, vec2(0.16, 0.28), vec2(0.08, 0.16));
	on += float((b >> 2) & 1) * box(p, vec2(0.84, 0.28), vec2(0.08, 0.16));
	on += float((b >> 3) & 1) * box(p, vec2(0.5, 0.5), vec2(0.30, 0.06));
	on += float((b >> 4) & 1) * box(p, vec2(0.16, 0.72), vec2(0.08, 0.16));
	on += float((b >> 5) & 1) * box(p, vec2(0.84, 0.72), vec2(0.08, 0.16));
	on += float((b >> 6) & 1) * box(p, vec2(0.5, 0.92), vec2(0.30, 0.06));
	return min(on, 1.0);
}

// Where the pen number k of a recorder stood at time t, 0 to 1 across the paper.
float pen(float t, float k) {
	float s = v_seed * 40.0 + k * 9.0;
	float sway = 0.10 * sin(t * 0.31 + s) + 0.06 * sin(t * 0.83 + s * 2.0) + 0.025 * sin(t * 2.7 + s);
	return 0.12 + 0.32 * k + 0.30 * power + sway;
}

vec3 status(float h) {
	return h < 0.45 ? GREEN : (h < 0.72 ? WHITE : (h < 0.92 ? AMBER : RED));
}

void vertex() {
	v_kind = int(round(COLOR.r * 16.0));
	v_seed = COLOR.g;
	v_cells = round(UV2);
}

void fragment() {
	vec2 grid = UV * v_cells;
	vec2 cell = floor(grid);
	vec2 q = fract(grid) - 0.5;
	float soft = clamp(length(fwidth(grid)) * 0.7, 0.002, 0.5);
	float h = hash(cell + 3.0);
	vec3 tone = INK;
	vec3 glow = vec3(0.0);
	if (v_kind == 1) {
		// The core seen from above: one lamp for every channel, rods in their own colours.
		vec2 c = (cell + 0.5) / v_cells * 2.0 - 1.0;
		float r = length(c);
		if (r > 0.985) {
			discard;
		}
		int k = int(cell.x) + 2 * int(cell.y);
		bool rod = k % 5 == 0;
		float heat = power * (1.3 - 0.45 * rods) * (1.0 - 0.6 * r * r) * (0.78 + 0.3 * sin(TIME * 0.35 + h * 40.0) * h);
		vec3 lamp = mix(vec3(0.30, 0.36, 0.10), vec3(0.85, 0.66, 0.16), clamp(heat, 0.0, 1.0));
		float bright = 0.10 + heat * 0.75;
		if (rod) {
			lamp = h < 0.5 ? GREEN : (h < 0.8 ? RED : BLUE);
			bright = 0.25 + 0.75 * power;
			if (alarm > 0.5) {
				lamp = RED;
				bright = 0.3 + blink(floor(r * 6.0));
			}
		}
		float dot_in = disc(q, 0.34, soft);
		float mean = 0.36;
		float share = mix(dot_in, mean, smoothstep(0.35, 0.9, soft));
		tone = mix(vec3(0.20, 0.21, 0.13), lamp * 0.5, share);
		glow = lamp * bright * share;
	} else if (v_kind == 2) {
		// Dials of the rods: how deep each one stands in the core.
		vec2 c = cell - (v_cells - 1.0) * 0.5;
		if (length(c) > (v_cells.x - 1.0) * 0.5 + 0.35 || length(q) > 0.38) {
			discard;
		}
		float deep = clamp(mix(1.0, rods + 0.22 * (h - 0.5), step(0.01, power)), 0.0, 1.0);
		float a = mix(-2.3, 2.3, deep) + 0.05 * sin(TIME * (0.2 + 0.3 * h) + h * 40.0);
		vec2 tip = vec2(sin(a), -cos(a)) * 0.29;
		float ring = smoothstep(0.30 - soft, 0.30, length(q)) * step(0.5, fract(atan(q.y, q.x) * 1.91));
		vec3 face = mix(CREAM, INK, ring * 0.7);
		float hand = line(q, vec2(0.0), tip, 0.035, soft);
		vec3 lamp = h < 0.6 ? GREEN : (h < 0.85 ? AMBER : BLUE);
		float spot = disc(q - vec2(0.0, 0.17), 0.07, soft);
		tone = mix(face, RED * 0.8, hand);
		glow = tone * 0.34 + lamp * spot * 0.9;
		if (alarm > 0.5) {
			glow += RED * 0.35 * blink(h);
		}
	} else if (v_kind == 3) {
		// Dark message boards over the wall.
		if (max(abs(q.x), abs(q.y)) > 0.44) {
			discard;
		}
		float age;
		float now = turning(cell, h, 24.0, age);
		bool lit = now > 0.82 && (age > 2.5 || blink(0.0) > 0.5);
		vec3 lamp = status(fract(now * 17.0));
		if (alarm > 0.5 && h < 0.42) {
			lit = blink(floor(h * 8.0)) > 0.5;
			lamp = h < 0.25 ? RED : AMBER;
		}
		float bar = step(abs(q.y - 0.08), 0.05) * step(abs(q.x), 0.3) + step(abs(q.y + 0.14), 0.05) * step(abs(q.x + 0.06), 0.24);
		tone = vec3(0.025, 0.028, 0.026);
		glow = lit ? lamp * (0.85 - 0.6 * bar) : vec3(0.03, 0.03, 0.026) * bar;
	} else if (v_kind == 4) {
		// Lamps behind the white labels: only the lit ones.
		float age;
		float now = turning(cell, h, 31.0, age);
		bool lit = now > 0.86 && (age > 2.5 || blink(1.0) > 0.5);
		vec3 lamp = status(fract(now * 23.0));
		if (alarm > 0.5 && h < 0.2) {
			lit = blink(floor(h * 20.0)) > 0.5;
			lamp = RED;
		}
		if (!lit || max(abs(q.x) * 1.02, abs(q.y)) > 0.41) {
			discard;
		}
		float bar = step(abs(q.y), 0.07) * step(abs(q.x), 0.28);
		tone = lamp * 0.4;
		glow = lamp * (0.75 - 0.55 * bar);
	} else if (v_kind == 5) {
		// Upright gauges: a red hand on a lit scale.
		vec2 p = vec2(q.x, 0.5 - fract(grid.y));
		if (abs(p.x) > 0.39 || abs(p.y) > 0.45) {
			discard;
		}
		float at = mix(-0.36, 0.30, clamp(power * (0.55 + 0.4 * h), 0.0, 1.0)) + 0.012 * sin(TIME * 0.9 + h * 30.0);
		float ticks = step(0.72, fract((p.y + 0.4) * 14.0)) * step(p.x, -0.06);
		float hand = step(abs(p.y - at), 0.02);
		tone = mix(mix(CREAM, INK, ticks * 0.8), RED * 0.8, hand);
		glow = tone * 0.42;
	} else if (v_kind == 6) {
		// Round gauges.
		if (length(q) > 0.43) {
			discard;
		}
		float a = mix(-2.2, 1.6, clamp(power * (0.6 + 0.4 * h), 0.0, 1.0)) + 0.03 * sin(TIME * 1.3 + h * 20.0);
		float turn = atan(q.x, -q.y);
		float ticks = step(0.33, length(q)) * step(length(q), 0.40) * step(0.62, fract(turn * 3.2)) * step(abs(turn), 2.3);
		float hot = step(0.36, length(q)) * step(length(q), 0.40) * step(1.7, turn) * step(turn, 2.3);
		float hand = line(q, vec2(-sin(a), cos(a)) * 0.08, vec2(sin(a), -cos(a)) * 0.34, 0.016, soft);
		tone = mix(mix(CREAM, INK, ticks * 0.85), RED * 0.8, hot);
		tone = mix(tone, INK, max(hand, disc(q, 0.05, soft)));
		glow = tone * 0.42;
	} else if (v_kind == 7) {
		// Small tubes: curves and rows of figures in green or amber.
		vec2 p = UV;
		vec3 lamp = v_seed < 0.5 ? vec3(0.25, 1.0, 0.45) : vec3(1.0, 0.62, 0.18);
		float w = fwidth(p.y) + 0.012;
		float wave = 0.62 - 0.42 * power * (0.7 + 0.3 * sin(p.x * 9.0 + TIME * 0.5) * sin(p.x * 23.0 + v_seed * 9.0));
		float on = 1.0 - smoothstep(w, w * 2.0, abs(p.y - wave));
		on = max(on, 0.25 * step(0.94, fract(p.x * 8.0)) + 0.25 * step(0.94, fract(p.y * 6.0)));
		vec2 t = floor(p * vec2(26.0, 16.0));
		on = max(on, 0.8 * step(0.80, p.y) * step(0.45, hash(t + floor(TIME * 1.6 + t.y * 0.4) * step(12.0, t.x) * vec2(3.0, 0.0))) * step(0.25, fract(p.y * 16.0)));
		on *= 0.82 + 0.18 * sin(p.y * 260.0);
		if (alarm > 0.5) {
			lamp = mix(lamp, RED, blink(0.0) * 0.8);
		}
		tone = vec3(0.01, 0.018, 0.014);
		glow = lamp * (on * 0.9 + 0.035);
	} else if (v_kind == 8) {
		// Field of coloured keys, one for each rod.
		vec2 c = (cell + 0.5) / v_cells * 2.0 - 1.0;
		if (dot(c, c) > 1.06 || h < 0.74 || max(abs(q.x), abs(q.y)) > 0.36) {
			discard;
		}
		vec3 lamp = status(fract(h * 31.0));
		tone = lamp * 0.5;
		float age;
		float pushed = step(0.9, turning(cell, h, 9.0, age)) * (1.0 - blink(h));
		glow = lamp * (0.25 + 0.55 * power) * (1.0 - 0.7 * pushed);
	} else if (v_kind == 10) {
		// Panels in the ceiling.
		tone = vec3(0.5);
		glow = mix(vec3(1.0, 0.86, 0.64), RED * (0.25 + 0.5 * blink(0.0)), alarm) * (0.03 + 0.87 * lamps);
	} else if (v_kind == 11) {
		// Recorders: the paper runs down, two pens draw on it at its upper edge.
		float back = max(UV.y - 0.04, 0.0) * 26.0;
		float rows = fract((TIME - back) * 0.22);
		float ruled = max(step(0.94, fract(UV.x * 6.0)), step(0.955, rows));
		tone = mix(CREAM, vec3(0.50, 0.44, 0.31), ruled * 0.6);
		vec2 w = vec2(fwidth(UV.x) + 0.012, 0.0);
		for (int k = 0; k < 2; k++) {
			float at = pen(TIME - back, float(k));
			float slope = abs(pen(TIME - back - 0.4, float(k)) - at) * 0.8;
			vec3 ink = k == 0 ? vec3(0.45, 0.03, 0.02) : vec3(0.02, 0.07, 0.30);
			float drawn = 1.0 - smoothstep(w.x + slope, (w.x + slope) * 1.7, abs(UV.x - at));
			tone = mix(tone, ink, drawn * step(0.04, UV.y));
			tone = mix(tone, INK, step(UV.y, 0.05) * step(abs(UV.x - at), 0.045));
		}
		glow = tone * 0.2;
	} else if (v_kind == 12) {
		// The value under a recorder in red figures.
		float value = 100.0 + 800.0 * clamp(pen(floor(TIME * 1.5) / 1.5, 0.0), 0.0, 1.0);
		int n = int(cell.x);
		int part = int(value / (n == 0 ? 100.0 : (n == 1 ? 10.0 : 1.0))) % 10;
		vec2 p = (fract(grid) - 0.18) / 0.64;
		float on = step(max(abs(p.x - 0.5), abs(p.y - 0.5)), 0.5) * figure(p, part);
		tone = vec3(0.02, 0.012, 0.012);
		glow = RED * (on * 0.95 + 0.02);
	} else {
		// A row of small lamps.
		q.y *= 0.9;
		if (length(q) > 0.30) {
			discard;
		}
		vec3 lamp = status(fract(h * 13.0));
		float age;
		float on = step(0.45, h < 0.6 ? h : turning(cell, h, 11.0, age));
		if (alarm > 0.5) {
			lamp = RED;
			on = blink(cell.x);
		}
		tone = lamp * 0.3;
		glow = lamp * on * 1.1;
	}
	ALBEDO = tone;
	EMISSION = glow;
	ROUGHNESS = 0.45;
	SPECULAR = 0.3;
}
