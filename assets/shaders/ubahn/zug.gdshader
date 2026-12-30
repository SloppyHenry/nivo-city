shader_type spatial;

#include "zug_flaeche.gdshaderinc"

void fragment() {
	skin(UV, ALBEDO, EMISSION, NORMAL_MAP);
	// From 0.7 on screen space reflections skip a surface; here they cost much and show nothing.
	ROUGHNESS = 0.72;
}
