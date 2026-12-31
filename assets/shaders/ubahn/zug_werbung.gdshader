shader_type spatial;
render_mode unshaded, shadows_disabled;
// Screens in the slopes of the modern train: every row of the sheet is one film of 64 pictures.
// The second UV map holds the row a screen begins with (v * 32); after a while it plays the next.

uniform sampler2D sheet : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
const float PICTURES = 64.0;
const float ROWS = 25.0;
const float FILMS = 24.0;
const float SPEED = 30.0;
/// So long one film plays (s).
const float PLAYS = 12.8;

void fragment() {
	float first = floor(UV2.y * 32.0 + 0.5);
	float t = TIME + first * 0.37;
	float row = mod(first + 5.0 * floor(t / PLAYS), FILMS);
	float picture = mod(floor(t * SPEED), PICTURES);
	vec2 size = vec2(1.0 / PICTURES, 1.0 / ROWS);
	vec2 at = (vec2(picture, row) + clamp(UV, 0.001, 0.999)) * size;
	ALBEDO = textureGrad(sheet, at, dFdx(UV) * size, dFdy(UV) * size).rgb;
}
