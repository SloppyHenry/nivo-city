shader_type spatial;
// Poles and straps: they fade right in front of the camera, never a cut pole across the picture.

#include "zug_flaeche.gdshaderinc"

const vec2 FADE = vec2(0.4, 0.75);

void fragment() {
	float near = clamp((length(VERTEX) - FADE.x) / (FADE.y - FADE.x), 0.0, 1.0);
	float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (near <= grain) {
		discard;
	}
	skin(UV, ALBEDO, EMISSION, NORMAL_MAP);
	ROUGHNESS = 0.45;
}
