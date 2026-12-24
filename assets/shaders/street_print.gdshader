// Posters, signs and stickers on street furniture ([StreetPrints]). UV2 holds the kind and the
// slot of a face, the instance data picks its motif from the sheet. Faces beyond the range of
// their kind collapse to a point.
shader_type spatial;

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic;
// Per kind: first cell (x, y, width, height) in the sheet.
uniform vec4 cells[16];
// Per kind: columns, motifs, range in metres, glow.
uniform vec4 kinds[16];
// Share of sticker slots that carry one; stickers are the last kind.
uniform float sticker_share = 0.42;
uniform int sticker_kind = 15;

varying flat float glow;

float dice(float a, float b) {
	return fract(sin(a * 91.7 + b * 47.3) * 4375.85);
}

void vertex() {
	int kind = int(UV2.x + 0.5);
	float slot = floor(UV2.y + 0.5);
	vec4 info = kinds[kind];
	int motif;
	bool shown = true;
	if (kind == sticker_kind) {
		motif = int(dice(INSTANCE_CUSTOM.x, slot) * info.y);
		shown = dice(INSTANCE_CUSTOM.y, slot + 7.0) < sticker_share;
	} else {
		// A step of 1 to 4 keeps the motifs of one object apart.
		int stride = 1 + int(INSTANCE_CUSTOM.y * 3.99);
		motif = int(INSTANCE_CUSTOM.x * info.y) + int(slot) * stride;
	}
	motif = motif % int(info.y);
	vec2 cell = vec2(float(motif % int(info.x)), float(motif / int(info.x)));
	vec4 rect = cells[kind];
	// A little inside the cell, so that neighbours do not bleed in.
	UV = rect.xy + (cell + mix(vec2(0.012), vec2(0.988), UV)) * rect.zw;
	glow = info.w;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!shown || distance(at, CAMERA_POSITION_WORLD) > info.z) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec4 print = texture(sheet, UV);
	if (print.a < 0.5) {
		discard;
	}
	ALBEDO = print.rgb;
	EMISSION = print.rgb * glow;
	ROUGHNESS = 0.7;
}
