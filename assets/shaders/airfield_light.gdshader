// Edge lights of runways and taxiways, lamps of masts and lanterns (AirfieldView): soft dots that
// always face the camera and never get smaller than a few pixels, so a runway can be read from
// afar. Instance colour = light, its alpha = size (m) of the dot.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Size of a dot per metre of distance and the distance (m) over which it goes out.
uniform float per_metre = 0.0042;
uniform vec2 fade = vec2(900.0, 1500.0);
uniform float strength = 1.1;
// Time from one flash to the next (s), 0 = steady; neighbours flash one after the other.
uniform float blink = 0.0;

varying float level;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	float away = distance(middle, CAMERA_POSITION_WORLD);
	float size = max(COLOR.a, away * per_metre);
	level = strength * (1.0 - smoothstep(fade.x, fade.y, away));
	if (blink > 0.0) {
		float beat = fract(TIME / blink + (middle.x + middle.z) * 0.08);
		float lit = smoothstep(0.0, 0.08, beat) * (1.0 - smoothstep(0.35, 0.55, beat));
		size *= lit;
	}
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = (VIEW_MATRIX * vec4(middle, 1.0)).xyz + vec3(VERTEX.xy * size, 0.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.12, 0.4, r);
	float halo = pow(max(1.0 - r, 0.0), 2.5) * 0.45;
	// Mixed over the ground, not only added to it: blue stays blue on bright paving.
	ALBEDO = COLOR.rgb * level;
	ALPHA = clamp(core + halo, 0.0, 1.0);
}
