// Screen panels of the Broadway islands (material prefix "bildschirm"): two spots in turn, each a
// clip with its lettering. Pictures are index pictures, the colours stand in `palette`.
// UV  = 0..1 per panel, v = 0 at the top edge.
// UV2 = (panel number, phase 0..1): every panel is at its own place in the programme.
// Layout of the textures: tools/dev/broadway/pack_clips.py.
shader_type spatial;
render_mode unshaded, cull_back;

const vec2 FRAME = vec2(192.0, 112.0);
const int COLUMNS = 8;
const int FRAMES = 120;
const int STILL_COLUMNS = 4;
const int SPOTS = 32;
const int GROUND = 31;
const vec2 CELL = vec2(452.0, 212.0);
const float BLOCK = 16.0;
// Seconds per spot; without motion the pictures change every CALM_S.
const float SPOT_S = 4.0;
const float CALM_S = 16.0;
// Frames of the wave of blocks to the next spot.
const float WAVE = 14.0;
// So much a picture is stretched before the ground fills the rest.
const float STRETCH = 1.12;

uniform sampler2D clip_a : filter_nearest, repeat_disable;
uniform sampler2D clip_b : filter_nearest, repeat_disable;
uniform sampler2D stills : filter_nearest, repeat_disable;
uniform sampler2D lettering : filter_nearest, repeat_disable;
uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
// First of the two spots of this channel.
uniform int first_spot = 0;
// Rows of the upright lettering of both spots; the picture stands right above it.
uniform float upright[2];
// The clips are loaded; otherwise the stills stand in.
uniform bool playing = false;
// Width by height of every panel of the mesh.
uniform float aspects[32];
uniform float brightness = 1.3;

varying flat float aspect;
varying flat float phase;

void vertex() {
	aspect = aspects[clamp(int(UV2.x + 0.5), 0, 31)];
	// Boards of one model hang in many places: each starts elsewhere in the programme.
	phase = UV2.y + fract(dot(MODEL_MATRIX[3].xz, vec2(0.137, 0.311)));
}

vec3 colour(int row, sampler2D sheet, ivec2 at) {
	int index = int(texelFetch(sheet, at, 0).r * 255.0 + 0.5);
	return texelFetch(palette, ivec2(index, row), 0).rgb;
}

// Plain ground of a spot in blocks of three tones.
vec3 ground(int spot, vec2 px) {
	vec2 block = floor(px / BLOCK);
	float tone = mod(block.x * 7.0 - block.y * 5.0, 3.0);
	float gain = tone < 0.5 ? 1.0 : (tone < 1.5 ? 1.33 : 0.76);
	return texelFetch(palette, ivec2(GROUND, spot), 0).rgb * gain;
}

vec3 picture(int spot, int frame, vec2 px) {
	ivec2 at = ivec2(px);
	if (!playing) {
		ivec2 cell = ivec2(spot % STILL_COLUMNS, spot / STILL_COLUMNS);
		return colour(spot, stills, cell * ivec2(FRAME) + at);
	}
	at += ivec2(frame % COLUMNS, frame / COLUMNS) * ivec2(FRAME);
	return spot % 2 == 0 ? colour(spot, clip_a, at) : colour(spot, clip_b, at);
}

bool inside(vec2 px, vec2 size) {
	return px.x >= 0.0 && px.y >= 0.0 && px.x < size.x && px.y < size.y;
}

// One spot in the layout 0 upright, 1 across, 2 band; px from the top left of the layout.
vec3 spot_at(int spot, int frame, int form, vec2 px) {
	float rows = upright[spot % 2];
	vec2 image = px - vec2(0.0, form == 0 ? 176.0 - rows : 0.0);
	if (inside(image, FRAME)) {
		return picture(spot, frame, image);
	}
	vec2 corner = form == 0 ? vec2(0.0, 288.0 - rows) : (form == 1 ? vec2(0.0, 112.0) : vec2(192.0, 0.0));
	vec2 size = form == 0 ? vec2(192.0, rows) : (form == 1 ? vec2(192.0, 44.0) : vec2(260.0, 112.0));
	vec2 text = px - corner;
	if (!inside(text, size)) {
		return ground(spot, px);
	}
	vec2 place = form == 0 ? vec2(260.0, 0.0) : (form == 1 ? vec2(260.0, 168.0) : vec2(0.0));
	vec2 cell = vec2(float(spot % 2), float(spot / 2)) * CELL;
	return colour(SPOTS + spot, lettering, ivec2(cell + place + text));
}

vec3 programme(vec2 uv, int form, vec2 size, vec2 canvas, vec2 repeats) {
	vec2 px = fract(clamp(uv, 0.0005, 0.9995) * repeats) * canvas;
	// The ground goes on above the picture and on both sides of it.
	px -= vec2((canvas.x - size.x) * 0.5, canvas.y - size.y);
	px = floor(px);
	float turn = (playing ? TIME / SPOT_S : TIME / CALM_S) + phase * 2.0;
	int spot = int(floor(turn)) % 2;
	float at = fract(turn) * float(FRAMES);
	if (playing) {
		float wave = (at - (float(FRAMES) - WAVE)) / WAVE;
		float column = floor(px.x / BLOCK) * BLOCK / size.x;
		if (px.y < size.y * clamp(wave * 2.0 - column, 0.0, 1.0)) {
			return spot_at(first_spot + 1 - spot, 0, form, px);
		}
	}
	return spot_at(first_spot + spot, int(at), form, px);
}

void fragment() {
	int form = aspect < 0.95 ? 0 : (aspect < 2.2 ? 1 : 2);
	vec2 size = form == 0 ? vec2(192.0, 288.0) : (form == 1 ? vec2(192.0, 156.0) : vec2(452.0, 112.0));
	float own = size.x / size.y;
	vec2 repeats = vec2(max(1.0, round(aspect / own)), max(1.0, round(own / aspect)));
	// How much wider than the layout one repetition is.
	float wide = aspect * repeats.y / repeats.x / own;
	vec2 canvas = size * vec2(max(1.0, wide / STRETCH), max(1.0, 1.0 / (wide * STRETCH)));
	// Four points instead of one as soon as several pixels of the picture fall on one of the screen.
	vec2 dx = dFdx(UV) * 0.25;
	vec2 dy = dFdy(UV) * 0.25;
	vec2 texels = (abs(dx) + abs(dy)) * 4.0 * repeats * canvas;
	vec3 c;
	if (max(texels.x, texels.y) > 1.0) {
		c = programme(UV + dx + dy, form, size, canvas, repeats);
		c += programme(UV + dx - dy, form, size, canvas, repeats);
		c += programme(UV - dx + dy, form, size, canvas, repeats);
		c += programme(UV - dx - dy, form, size, canvas, repeats);
		c *= 0.25;
	} else {
		c = programme(UV, form, size, canvas, repeats);
	}
	ALBEDO = c * brightness;
}
