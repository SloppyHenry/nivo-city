shader_type spatial;
// Water plants: narrow at the root and fanning out upwards, every clump with its own height,
// lean and bend, swaying slowly. `spread` (width, height) makes the low broad-leaved kind.
render_mode cull_disabled;

uniform vec4 color : source_color;
uniform vec4 tip : source_color;
uniform float sway = 0.12;
uniform vec2 spread = vec2(0.35, 1.0);
// A few clumps glow at their tips (emission only, no light source).
uniform vec4 glow : source_color;
uniform float glow_share = 0.15;

varying float up;
varying float lit;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 h = fract(sin(vec2(dot(floor(root.xz), vec2(12.7, 31.3)), dot(floor(root.xz), vec2(7.1, 17.9))))
		* 437.585);
	up = clamp(VERTEX.y / 1.2, 0.0, 1.0);
	lit = step(fract(h.x * 7.31 + h.y * 3.17), glow_share);
	VERTEX.y *= spread.y * (0.7 + 0.6 * h.x);
	VERTEX.xz *= spread.x * (0.5 + up * 0.9);  // narrow root, open top
	vec2 lean = (h - 0.5) * 0.5;
	float phase = root.x * 0.7 + root.z * 0.4;
	float bend = up * up;
	VERTEX.xz += lean * bend;
	VERTEX.x += sin(TIME * 0.9 + phase) * bend * sway;
	VERTEX.z += cos(TIME * 0.7 + phase * 1.3) * bend * sway * 0.6;
}

void fragment() {
	ALBEDO = mix(color.rgb, tip.rgb, up);
	ROUGHNESS = 0.8;
	EMISSION = glow.rgb * lit * smoothstep(0.6, 1.0, up) * (0.8 + 0.2 * sin(TIME * 1.3 + up * 4.0));
}
