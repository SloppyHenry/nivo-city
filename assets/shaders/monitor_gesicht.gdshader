// Screen of a monitor head: dark glossy glass with a glowing pixel expression from the mask
// atlas (R = foreground, G = accent). UV 0..1 is the centered 4:3 face area, outside is glass only.
shader_type spatial;
render_mode cull_back;

uniform sampler2D atlas : filter_linear, repeat_disable, hint_default_black;
uniform ivec2 atlas_zellen = ivec2(6, 4);
uniform ivec2 pixel = ivec2(16, 12);
uniform vec3 glas : source_color = vec3(0.039, 0.078, 0.11);
// Atlas cell shown while blinking (eyes closed).
uniform int zelle_blinzeln = 9;
instance uniform int zelle = 0;
instance uniform vec3 farbe : source_color = vec3(0.13, 0.9, 1.0);
instance uniform vec3 akzent : source_color = vec3(1.0, 0.18, 0.82);
instance uniform float helligkeit = 4.0;
instance uniform float stoerung : hint_range(0.0, 1.0) = 0.0;   // 1 = brief glitch (hit, fright)
instance uniform float lidschlag : hint_range(0.0, 1.0) = 0.0;   // > 0 = blinks on its own, value = phase
instance uniform float bild : hint_range(0.0, 1.0) = 1.0;   // 0 = screen off, only glass
// Brightest emission channel: above it the glow turns the small face into an
// overexposed blob. The color is scaled as a whole, so the hue stays.
uniform float emission_peak = 1.6;
// From this view distance (m) the emission falls off with 1/distance down to
// far_floor: the glow spreads in screen space, so a distant face would
// otherwise bloom far beyond its few pixels.
uniform float near_m = 4.0;
uniform float far_floor = 0.3;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// Cell to show now: closed eyes for 0.12 s every 3 to 6 s if the figure blinks on its own.
int current_cell() {
	float period = 3.0 + 3.0 * lidschlag;
	bool closed = lidschlag > 0.0 && mod(TIME + lidschlag * 97.0, period) < 0.12;
	return closed ? zelle_blinzeln : zelle;
}

void fragment() {
	vec2 size = vec2(pixel);
	vec2 p = UV * size;
	vec2 width = max(fwidth(p), vec2(0.0001));
	p.x += stoerung * (h(vec2(floor(p.y), floor(TIME * 20.0))) - 0.5) * 0.3 * size.x;
	// Hard pixels with edges one screen pixel wide, so distant faces do not flicker.
	vec2 edge = floor(p + 0.5);
	vec2 texel = clamp(edge + clamp((p - edge) / width, -0.5, 0.5), vec2(0.5), size - 0.5);
	int cell = current_cell();
	vec2 origin = vec2(float(cell % atlas_zellen.x), float(cell / atlas_zellen.x));
	vec2 m = textureLod(atlas, (origin + texel / size) / vec2(atlas_zellen), 0.0).rg;
	vec2 inside = step(vec2(0.0), p) * step(p, size);
	m *= inside.x * inside.y * bild;

	vec3 c = farbe * m.r + akzent * m.g;
	float mask = clamp(max(m.r, m.g), 0.0, 1.0);
	ALBEDO = mix(glas, c, mask);
	ROUGHNESS = mix(0.1, 0.2, mask);
	vec3 e = c * helligkeit;
	float peak = max(e.r, max(e.g, e.b));
	e *= min(1.0, emission_peak * mask / max(peak, 0.0001));
	float dist = length(VERTEX);
	EMISSION = e * clamp(near_m / max(dist, 0.001), far_floor, 1.0);
}
