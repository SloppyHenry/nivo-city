shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
// Falling water and spray at night: thin streaks running down (UV.y), dim and soft so a
// waterfall reads without glowing. COLOR.r = how full the fall is, COLOR.g = 1.
// spray = 1 for the veils at the foot (noise puffs instead of streaks).

uniform vec3 water_color : source_color;
uniform vec3 foam_color : source_color;
uniform float spray = 0.0;
uniform float speed = 1.6;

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

void fragment() {
	float full = COLOR.r;
	float n = noise(vec2(UV.x * 14.0, UV.y * 3.0 - TIME * speed * 3.0));
	float streak = smoothstep(0.45, 0.85, n);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.12, 1.0 - UV.x);
	vec3 col = mix(water_color, foam_color, streak * (0.35 + 0.4 * full));
	float a = (0.55 + 0.3 * streak) * edge;
	if (spray > 0.5) {
		float puff = noise(UV * 4.0 + vec2(TIME * 0.3, -TIME * 0.5));
		a = puff * (1.0 - UV.y * 0.2) * edge * smoothstep(0.0, 0.5, UV.y) * 0.22 * full;
		col = foam_color;
	}
	ALBEDO = col;
	ALPHA = a;
}
