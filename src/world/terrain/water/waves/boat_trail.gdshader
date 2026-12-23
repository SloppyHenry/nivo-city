shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Churned stern water of a boat ([BoatTrail]): flakes on a band that thin out with age and
// towards the band's sides. COLOR.r = across (0..1), COLOR.g = life left (1 new, 0 gone).

uniform vec3 foam : source_color = vec3(0.6, 0.8, 0.85);

varying vec3 world;

float trail_hash(vec2 p) {
	return fract(sin(dot(p, vec2(27.17, 113.91))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = abs(COLOR.r * 2.0 - 1.0);
	float life = COLOR.g;
	// Dense churn in the middle while young, flakes at the sides and when old.
	float cover = life * (1.0 - across * across) * 0.85;
	float n = trail_hash(floor(world.xz * 14.0)) * 0.6 + trail_hash(floor(world.xz * 4.0) + 3.7) * 0.4;
	float flake = smoothstep(cover, cover - 0.08, n);
	ALBEDO = foam;
	EMISSION = foam * 0.18;
	ALPHA = flake * (0.35 + 0.4 * life);
}
