// Shared terrain look (terrain.gdshader, terrain_ghost.gdshader): pre-shaded vertex colors,
// brightened, with contour lines (every 4 m), so slopes, cuts and embankments are readable
// at night. Embankments (COLOR.a = steepness) are earth-colored and hatched with fine
// contour lines (every 0.5 m). Tunnel mouths cut holes (TerrainView.set_portals).

uniform vec3 line_color : source_color = vec3(0.13, 0.9, 1.0);
uniform vec3 slope_color : source_color = vec3(0.6, 0.57, 0.5);
uniform float gain = 2.6;
// Extra color of the ground kinds against the pale tint of high ground, full from 12 m
// (map editor); 0 = as painted.
uniform float vivid = 0.0;
uniform float interval = 4.0;
uniform float slope_interval = 0.5;
// Tunnel mouths: a = (x, z, dir x, dir z), b = (half width, depth in front, depth behind,
// highest y of the hole).
uniform int portal_count = 0;
uniform vec4 portal_a[32];
uniform vec4 portal_b[32];
// Render layers of the cameras behind the mirrored pictures (CityMirror.SEEN).
const uint MIRROR_LAYERS = 0xFFFFu;
varying float h;
varying vec3 wpos;

float contour(float t) {
	float d = abs(fract(t + 0.5) - 0.5) / max(fwidth(t), 0.0001);
	return 1.0 - smoothstep(0.0, 1.4, d);
}

bool in_portal(vec3 p) {
	for (int i = 0; i < portal_count; i++) {
		vec2 rel = p.xz - portal_a[i].xy;
		float along = dot(rel, portal_a[i].zw);
		float side = abs(dot(rel, vec2(-portal_a[i].w, portal_a[i].z)));
		vec4 b = portal_b[i];
		if (side < b.x && along > -b.y && along < b.z && p.y < b.w) {
			return true;
		}
	}
	return false;
}

void vertex() {
	h = VERTEX.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Call in fragment() after the portal test (discard is only allowed there); layers =
// CAMERA_VISIBLE_LAYERS. The mirrored pictures have no lines: they are too small, there the
// lines would run together into one bright area.
vec3 terrain_albedo(vec4 col, uint layers) {
	float lines = layers == MIRROR_LAYERS ? 0.0 : 1.0;
	float line = contour(h / interval);
	line *= smoothstep(0.6, 1.6, h) * lines;
	float steep = col.a;
	vec3 base = pow(col.rgb, vec3(2.2)) * gain;
	float grey = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = max(base + (base - vec3(grey)) * vivid * clamp(h / 12.0, 0.0, 1.0), vec3(0.0));
	base = mix(base, slope_color * 0.45, steep * 0.8);
	float hatch = contour(h / slope_interval) * steep * lines;
	vec3 albedo = mix(base, line_color * 0.5, line * 0.55);
	return mix(albedo, slope_color, hatch * 0.75);
}
