shader_type spatial;
render_mode unshaded, cull_disabled;
// Rivers and lakes at night: dark water that gets darker with depth, slow neon glints that
// drift with the flow (rivers: along UV.y, faster on steep stretches), foam at the water's
// edge and white water on rapids. COLOR: r = depth 0..1, g = gradient 0..1, b = river.

uniform vec3 deep_color : source_color;
uniform vec3 shallow_color : source_color;
uniform vec3 spark_color : source_color;
uniform vec3 glow_color : source_color;
uniform float flow = 1.0;
uniform float gain = 1.4;
varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = COLOR.r;
	float grade = COLOR.g;
	vec3 base = mix(shallow_color, deep_color, smoothstep(0.0, 0.8, depth)) * gain;
	// Flow coordinates: across in half widths, along in m, moving downstream.
	float speed = 1.2 + grade * 7.0;
	vec2 fl = vec2(UV.x * 2.5, UV.y * 0.12 - TIME * speed * 0.12);
	vec2 still = world.xz * 0.06 + vec2(TIME * 0.02, TIME * 0.013);
	vec2 q = mix(still, fl, flow);
	float n = noise(q * vec2(1.0, 1.0)) * 0.6 + noise(q * 3.1 + 7.0) * 0.4;
	float streak = smoothstep(0.62, 0.9, n);
	float edge = 1.0 - smoothstep(0.0, 0.12, depth);
	float rapid = grade * smoothstep(0.45, 0.8, noise(q * vec2(1.5, 2.0) + 3.0));
	float foam = clamp(edge * (0.4 + 0.6 * n) + rapid * 0.8, 0.0, 1.0);
	vec3 col = base + spark_color * streak * 0.12 * (1.0 - foam);
	col = mix(col, glow_color * 0.4, foam * 0.5);
	ALBEDO = col;
}
