shader_type spatial;
render_mode cull_back;
// Front of the control cabinet of a wind turbine (WindTurbineScreens). The picture gives the plate
// with its scales; hands, lamps and the turned knobs are drawn over it. Places are shares of the
// width, heights already doubled, because the picture is twice as high as wide.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Wind, power and turns a minute, each as a share of its scale.
uniform vec3 values = vec3(0.0);
// Running, following the wind, brake, storm: 0 or 1.
uniform vec4 lamps = vec4(0.0);
// Knobs for the works, the blades and the nacelle: 0 left, 1 right.
uniform vec3 knobs = vec3(1.0, 0.0, 0.0);

const vec3 INK = vec3(0.034, 0.024, 0.020);
const vec3 KNOB = vec3(0.045, 0.030, 0.024);
const vec3 GRIP = vec3(0.110, 0.070, 0.050);
const vec3 MARK = vec3(0.780, 0.700, 0.540);
const vec3 GREEN = vec3(0.32, 0.88, 0.64);
const vec3 AMBER = vec3(0.95, 0.42, 0.10);
const vec3 YELLOW = vec3(0.95, 0.70, 0.12);
const float LAMP_Y = 1.1622;
const float KNOB_Y = 1.4160;

float line(vec2 p, vec2 a, vec2 b, float wide, float soft) {
	vec2 way = b - a;
	float t = clamp(dot(p - a, way) / dot(way, way), 0.0, 1.0);
	return 1.0 - smoothstep(wide - soft, wide + soft, length(p - a - way * t));
}

vec3 hand(vec3 tone, vec2 p, vec2 mid, float size, float at, float soft) {
	float w = radians(135.0 + 270.0 * clamp(at, 0.0, 1.0));
	vec2 way = vec2(cos(w), sin(w));
	return mix(tone, INK, line(p, mid - way * size * 0.18, mid + way * size, 0.006, soft));
}

vec3 knob(vec3 tone, vec2 p, float x, float at, float soft) {
	vec2 mid = vec2(x, KNOB_Y);
	float w = radians(mix(225.0, 315.0, at));
	vec2 way = vec2(cos(w), sin(w));
	tone = mix(tone, KNOB, line(p, mid, mid + vec2(0.0001, 0.0), 0.069, soft));
	tone = mix(tone, GRIP, line(p, mid - way * 0.045, mid + way * 0.045, 0.018, soft));
	return mix(tone, MARK, line(p, mid + way * 0.022, mid + way * 0.050, 0.005, soft));
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y * 2.0);
	float soft = fwidth(UV.x) + 0.0005;
	vec3 tone = texture(picture, UV).rgb;
	// Hands tremble a little while it runs
	float shake = 0.006 * sin(TIME * 7.0) * step(0.01, values.z);
	tone = hand(tone, p, vec2(0.5, 0.3710), 0.1405, values.x + 0.012 * sin(TIME * 1.9), soft);
	tone = hand(tone, p, vec2(0.2754, 0.8300), 0.1199, values.y + shake, soft);
	tone = hand(tone, p, vec2(0.7246, 0.8300), 0.1199, values.z + shake, soft);
	tone = knob(tone, p, 0.2148, knobs.x, soft);
	tone = knob(tone, p, 0.5, knobs.y, soft);
	tone = knob(tone, p, 0.7852, knobs.z, soft);
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 mid = vec2(0.1758 + 0.1621 * float(i), LAMP_Y);
		// Brake and storm blink
		float on = lamps[i] * (i < 2 ? 1.0 : step(0.5, fract(TIME * 1.2)));
		vec3 color = i < 2 ? GREEN : (i == 2 ? AMBER : YELLOW);
		glow += color * on * line(p, mid, mid + vec2(0.0001, 0.0), 0.024, soft);
	}
	ALBEDO = tone;
	ROUGHNESS = 0.7;
	EMISSION = tone * 0.12 + glow;
}
