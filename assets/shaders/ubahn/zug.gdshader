shader_type spatial;

#include "zug_flaeche.gdshaderinc"

void fragment() {
	skin(UV, ALBEDO, EMISSION, NORMAL_MAP);
	ROUGHNESS = 0.6;
}
