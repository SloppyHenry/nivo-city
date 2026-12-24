shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Churned stern water of a boat ([BoatTrail]): flakes on a band that thin out with age and
// towards the band's sides. COLOR.r = across (0..1), COLOR.g = life left (1 new, 0 gone),
// COLOR.b = foam by the way behind the stern, COLOR.a = power of the boat (0 slow, 1 fast).

#include "res://src/world/terrain/water/waves/water_waves.gdshaderinc"

// Few light flakes on churned water that is hardly lighter than the water around it.
uniform vec3 foam : source_color = vec3(0.45, 0.6, 0.64);
uniform vec3 churn : source_color = vec3(0.2, 0.33, 0.4);
uniform float strength = 1.0;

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
	// The band begins under the stern: never inside the boat.
	if (field_held(world) < 0.5) {
		discard;
	}
	float life = COLOR.g;
	float coarse = trail_noise(world.xz * 1.6 + 3.7);
	float fine = trail_noise(world.xz * 6.0) * 0.6 + trail_noise(world.xz * 13.0 + 9.1) * 0.4;
	// The sides are ragged: noise moves them in and out, so no straight edge remains.
	float across = abs(COLOR.r * 2.0 - 1.0) + (coarse - 0.5) * 0.7 + (fine - 0.5) * 0.3;
	float body = (1.0 - smoothstep(0.05, 0.85, across)) * COLOR.b * mix(0.55, 1.0, COLOR.a);
	// Churn that is densest at the stern and breaks up into flakes with way and age.
	float cover = body * mix(0.2, 0.68, life * life);
	float n = fine * 0.7 + coarse * 0.3;
	float flake = smoothstep(cover + 0.06, cover - 0.12, n);
	float spark = smoothstep(cover * 0.62 + 0.03, cover * 0.62 - 0.05, n);
	// Unlit: the colour is what one sees, so it stays dark enough for the night.
	ALBEDO = mix(churn, foam, spark);
	float milk = body * life * life * 0.1;
	// Nothing at the outermost line of the band, wherever the noise stands.
	float rim = 1.0 - smoothstep(0.8, 1.0, abs(COLOR.r * 2.0 - 1.0));
	float cloth = flake * mix(0.28, 0.45, spark) * mix(0.5, 1.0, life);
	ALPHA = max(milk, cloth * mix(0.6, 1.0, COLOR.a)) * strength * rim * smoothstep(0.0, 0.15, life);
}
