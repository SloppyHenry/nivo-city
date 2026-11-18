// Neon Pixel City – screen panels of the Broadway islands (material prefix "bildschirm").
// UV  = 0..1 per panel (u right as seen from outside; in Godot v = 0 is the top edge).
// UV2 = (panel number, phase 0..1; glTF stores it as 1 - phase, which does not matter) – every panel gets its own offset in the animation.
// frames: sprite sheet with columns × rows frames of 32×18 px (row by row, top left first).
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D frames : source_color, filter_nearest, repeat_disable;
uniform int columns = 1;
uniform int rows = 1;
uniform int frame_count = 1;
uniform float fps = 4.0;
uniform float brightness = 2.5;
// 0 = all panels in sync, 1 = every panel starts at its own frame (from UV2.y)
uniform float phase_spread = 1.0;
// Optional: flicker/scanline strength, 0 = off
uniform float scanlines = 0.15;

void fragment() {
	float phase = UV2.y * phase_spread;
	int n = max(frame_count, 1);
	int f = int(floor(TIME * fps + phase * float(n))) % n;
	vec2 cell = vec2(float(f % max(columns, 1)), float(f / max(columns, 1)));
	vec2 uv = UV;                               // glTF import already puts v = 0 at the top
	uv = (cell + clamp(uv, 0.001, 0.999)) / vec2(float(max(columns, 1)), float(max(rows, 1)));
	vec3 c = texture(frames, uv).rgb;
	float line = 1.0 - scanlines * step(0.5, fract(UV.y * 18.0));
	ALBEDO = c * brightness * line;
}
