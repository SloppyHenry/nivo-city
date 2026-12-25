// Holes of the tunnel mouths in the terrain (TerrainView.set_portals).

// Tunnel mouths: a = (x, z, dir x, dir z), b = (half width, depth in front, depth behind,
// highest y of the hole).
uniform int portal_count = 0;
uniform vec4 portal_a[32];
uniform vec4 portal_b[32];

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
