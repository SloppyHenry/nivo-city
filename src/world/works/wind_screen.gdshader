shader_type spatial;
render_mode cull_back, unshaded;
// Screen of a wind turbine (WindTurbineScreens): its rotor as it turns, the wind of the last
// minute as a running curve, the power as a column and a lamp. Its right half stays free for numbers.

// Width by height.
uniform float aspect = 1.4;
uniform float angle = 0.0;
// Wind and power, 0 to 1, and how far the blades are out of the wind, 0 to 1.
uniform float wind = 0.3;
uniform float power = 0.0;
uniform float feathered = 0.0;

const vec3 GROUND = vec3(0.006, 0.020, 0.030);
const vec3 GRID = vec3(0.012, 0.060, 0.075);
const vec3 TEAL = vec3(0.20, 0.85, 0.80);
const vec3 WHITE = vec3(0.75, 0.85, 0.85);
const vec3 AMBER = vec3(0.95, 0.45, 0.08);
const vec3 GREEN = vec3(0.12, 0.75, 0.22);
const float FLOOR = 0.72;

float part(vec2 p, vec2 a, vec2 b, float wide) {
	vec2 way = b - a;
	float t = clamp(dot(p - a, way) / dot(way, way), 0.0, 1.0);
	float soft = fwidth(p.y) + 0.0005;
	return 1.0 - smoothstep(wide - soft, wide + soft, length(p - a - way * t));
}

float gust(float t) {
	return 0.5 * sin(t * 1.7) + 0.3 * sin(t * 4.1 + 1.0) + 0.2 * sin(t * 9.7);
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y);
	vec3 c = GROUND;
	vec2 mesh = abs(fract(p * 10.0) - 0.5);
	c = mix(c, GRID, step(0.47, max(mesh.x, mesh.y)) * 0.6);
	// Tower and rotor
	vec2 hub = vec2(aspect * 0.27, 0.34);
	c = mix(c, GRID * 3.0, part(p, hub, vec2(hub.x, FLOOR - 0.03), 0.014));
	float slim = mix(0.020, 0.008, feathered);
	for (int i = 0; i < 3; i++) {
		float w = angle + float(i) * TAU / 3.0;
		c = mix(c, WHITE, part(p, hub, hub + vec2(sin(w), -cos(w)) * 0.27, slim));
	}
	c = mix(c, TEAL, part(p, hub, hub + vec2(0.0001, 0.0), 0.035));
	// Power as a column of steps
	vec2 bar = vec2((p.x - aspect * 0.49) / 0.05, (FLOOR - 0.06 - p.y) / 0.56);
	if (bar.x > 0.0 && bar.x < 1.0 && bar.y > 0.0 && bar.y < 1.0 && fract(bar.y * 12.0) > 0.25) {
		c = floor(bar.y * 12.0) / 12.0 < power ? mix(TEAL, AMBER, step(0.8, bar.y)) : GRID;
	}
	// Curve of the wind, running to the left
	if (p.y > FLOOR) {
		float high = clamp(wind + 0.12 * gust(p.x * 5.0 + TIME * 0.35), 0.02, 1.0);
		float y = 1.0 - 0.03 - high * (1.0 - FLOOR - 0.06);
		c = mix(c, TEAL * 0.18, step(y, p.y));
		c = mix(c, TEAL, 1.0 - smoothstep(0.008, 0.016, abs(p.y - y)));
	}
	// Lamp: green while it makes power, blinking amber while it stands
	float on = power > 0.01 ? 1.0 : step(0.5, fract(TIME * 0.8));
	vec3 lamp = power > 0.01 ? GREEN : AMBER;
	c = mix(c, lamp, on * part(p, vec2(aspect - 0.07, 0.07), vec2(aspect - 0.0699, 0.07), 0.025));
	// A line that wanders over the screen
	c *= 1.0 + 0.25 * smoothstep(0.96, 1.0, fract(UV.y - TIME * 0.15));
	ALBEDO = c;
}
