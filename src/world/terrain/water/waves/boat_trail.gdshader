shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Churned stern water of a boat ([BoatTrail]): flakes on a band that thin out with age and
// towards the band's sides. COLOR.r = across (0..1), COLOR.g = life left (1 new, 0 gone).

uniform vec3 foam : source_color = vec3(0.6, 0.8, 0.85);

varying vec3 world;

float trail_hash(vec2 p) {
	return fract(sin(dot(p, vec2(27.17, 113.91))) * 43758.5453);
}

// Smooth value noise, so flakes have soft round edges instead of square cells.
float trail_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = trail_hash(i);
	float b = trail_hash(i + vec2(1.0, 0.0));
	float c = trail_hash(i + vec2(0.0, 1.0));
	float d = trail_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = abs(COLOR.r * 2.0 - 1.0);
	float life = COLOR.g;
	// Dense churn in the middle while young, flakes at the sides and when old.
	float cover = life * life * (1.0 - across * across) * 0.55;
	float n = trail_noise(world.xz * 7.0) * 0.6 + trail_noise(world.xz * 2.0 + 3.7) * 0.4;
	float flake = smoothstep(cover, cover - 0.12, n);
	ALBEDO = foam;
	EMISSION = foam * 0.18;
	// A soft churned stripe right behind the stern that runs out backwards, flakes on top.
	float stripe = life * life * (1.0 - smoothstep(0.2, 1.0, across)) * 0.3;
	ALPHA = max(stripe, flake * (0.25 + 0.35 * life));
}
