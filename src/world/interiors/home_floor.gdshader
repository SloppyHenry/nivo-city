shader_type spatial;
// Textured floor of an apartment (parquet, tiles, carpet).

#include "home_surface.gdshaderinc"

uniform float rough = 0.85;

varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec3 n = normalize(lnorm);
	vec2 uv = surface_uv(lpos, n);
	ALBEDO = surface_albedo(uv);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(surface_normal(uv, n), 0.0)).xyz);
	ROUGHNESS = rough;
}
