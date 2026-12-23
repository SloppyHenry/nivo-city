shader_type spatial;
render_mode cull_disabled;
// Wall height cut shader (100% / 50% / 10%) + built-in interior wall demolition cutouts.
// The editor's automatic mode cuts the walls on the room sides facing the camera (HomeWallCut).

#include "home_surface.gdshaderinc"

uniform vec3 albedo_col : source_color = vec3(0.22, 0.22, 0.28);
uniform vec3 rim_col : source_color = vec3(0.13, 0.9, 1.0);
uniform float rough = 0.88;
uniform float cut_y = 100.0;
uniform float base_y = 0.0;
uniform int cutout_count = 0;
uniform vec4 cutouts[16];
uniform bool auto_cut = false;
uniform mat4 room_inv;
uniform vec2 cut_side = vec2(0.0);
uniform vec2 cut_half = vec2(100.0);
uniform float cut_low = 0.35;

varying vec3 lpos;
varying vec3 wpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float y = lpos.y + base_y;
	if (y > cut_y) {
		discard;
	}
	float shown_top = cut_y;
	if (auto_cut) {
		vec3 r = (room_inv * vec4(wpos, 1.0)).xyz;
		bool near_x = cut_side.x * r.x > cut_half.x;
		bool near_z = cut_side.y * r.z > cut_half.y;
		if ((near_x || near_z) && r.y > cut_low) {
			discard;
		}
		if (near_x || near_z) {
			shown_top = cut_low;
		}
	}
	if (base_y < 0.01) {
		for (int i = 0; i < 16; i++) {
			if (i >= cutout_count) {
				break;
			}
			vec4 c = cutouts[i];
			if (lpos.x >= c.x && lpos.x <= c.z && lpos.z >= c.y && lpos.z <= c.w) {
				discard;
			}
		}
	}
	float rim = smoothstep(shown_top - 0.04, shown_top, y) * step(shown_top, 20.0);
	vec3 col = albedo_col;
	if (surf_tile > 0.0) {
		vec3 n = normalize(lnorm);
		vec2 uv = surface_uv(lpos, n);
		col = surface_albedo(uv);
		vec3 bent = (VIEW_MATRIX * MODEL_MATRIX * vec4(surface_normal(uv, n), 0.0)).xyz;
		NORMAL = normalize(FRONT_FACING ? bent : -bent);
	}
	ALBEDO = mix(col, rim_col, rim * 0.45);
	ROUGHNESS = rough;
}
