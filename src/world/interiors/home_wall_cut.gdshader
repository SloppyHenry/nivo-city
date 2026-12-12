shader_type spatial;
render_mode cull_disabled;
// Wall height cut shader (100% / 50% / 10%) + built-in interior wall demolition cutouts.

uniform vec3 albedo_col : source_color = vec3(0.22, 0.22, 0.28);
uniform vec3 rim_col : source_color = vec3(0.13, 0.9, 1.0);
uniform float rough = 0.88;
uniform float cut_y = 100.0;
uniform float base_y = 0.0;
uniform int cutout_count = 0;
uniform vec4 cutouts[16];

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float y = lpos.y + base_y;
	if (y > cut_y) {
		discard;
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
	float rim = smoothstep(cut_y - 0.04, cut_y, y) * step(cut_y, 20.0);
	ALBEDO = mix(albedo_col, rim_col, rim * 0.45);
	ROUGHNESS = rough;
}
