shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_disabled;
// Tunnel in the dark: only the wall lamps light it, one every 8 m. Rust puts the distance to
// the nearest row of lamps into UV.x and the way along the tunnel into UV.y (both in m).

uniform vec3 lamp : source_color = vec3(1.0);
uniform float energy = 1.6;
uniform float dark = 0.05;

const float EVERY = 8.0;

void fragment() {
	float along = abs(mod(UV.y, EVERY) - EVERY * 0.5);
	float d2 = UV.x * UV.x + along * along;
	vec3 base = COLOR.rgb;
	ALBEDO = base;
	ROUGHNESS = 1.0;
	EMISSION = base * lamp * (dark + energy / (1.0 + 0.9 * d2));
}
