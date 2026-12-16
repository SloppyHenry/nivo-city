// Dents of a damaged car body. Each dent: x, z of the hit spot in the car frame (m, +z front)
// and its depth (m); 0 depth = no dent.

float dent_at(vec3 p, vec3 d) {
	if (d.z <= 0.0) {
		return 0.0;
	}
	float fall = 1.0 - smoothstep(0.15, 0.75 + d.z * 1.6, distance(p.xz, d.xy));
	float crumple = 0.65 + 0.35 * sin(p.x * 9.0 + p.y * 13.0) * sin(p.z * 7.0 + p.y * 5.0);
	return fall * crumple * d.z;
}

vec3 dented(vec3 p, vec3 a, vec3 b, vec3 c) {
	vec3 ds[3] = {a, b, c};
	for (int i = 0; i < 3; i++) {
		float k = dent_at(p, ds[i]);
		vec2 inward = -ds[i].xy / max(length(ds[i].xy), 0.001);
		p.xz += inward * k;
		p.y -= k * 0.3 * smoothstep(0.5, 1.2, p.y);
	}
	return p;
}
