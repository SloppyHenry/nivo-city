// Surface of the water; include after water_surface (and water_trace for WATER_FULL).

void fragment() {
	float dist = length(VERTEX);
	float calm = smoothstep(CALM.x, CALM.y, dist);
	float grade = COLOR.g;
	bool river = COLOR.b > 0.5;
	vec2 p = river ? vec2(UV.x * COLOR.a * HALF_WIDTH, UV.y) : world.xz;
#ifdef WATER_ROOFED
	float wind = 0.0;
#else
	float wind = clamp(weather.z, 0.0, 1.0);
#endif
	vec2 slope = slopes(p, river ? 0.9 : 0.0, wind);
	if (river && grade > 0.02) {
		slope += rapids(p, grade) * grade * 1.6;
	}
	vec3 side = normalize(across);
	vec3 along = vec3(-side.z, 0.0, side.x);
	vec3 up = normalize(vec3(0.0, 1.0, 0.0)
		+ (side * slope.x + along * slope.y) * wave_strength * mix(1.0, 0.12, calm));
	// Waves from movement and rain rings (water_waves.gdshaderinc), slopes in world space.
	if (field_held(world) < 0.5 || other_sea(world.xz)) {
		discard;
	}
	vec3 moved = field_wave(world);
	vec2 stir = moved.xy + rain_rings(world.xz, dist);
	// The wind's waves; near walls and hulls the field holds what they throw back.
	float swell = 0.3;
#ifndef WATER_ROOFED
	float clock = wave_info.w > 0.0 ? wave_info.w : TIME;
	float pace = chop_speed(wave_info.z);
	float near = 1.0 - smoothstep(30.0, 80.0, dist);
	stir += chop_slope(world.xz, clock, wind, pace, near) * WAVE_GAIN * (1.0 - calm);
	swell = 0.5 + 0.7 * chop_height(world.xz, clock, wind, pace) / chop_top(wind);
#endif
	vec3 still = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	up = normalize(up - vec3(stir.x, 0.0, stir.y));
	vec3 n = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	vec3 nr = n;

	// Depth straight down below this pixel, in m.
	float deep = COLOR.r * 4.0;
	float edge = 1.0;
	if (has_bed) {
		vec3 bed = view_at(SCREEN_UV, INV_PROJECTION_MATRIX);
		float down = max(world.y - (INV_VIEW_MATRIX * vec4(bed, 1.0)).y, 0.0);
		edge = smoothstep(0.0, EDGE, down);
		deep = down;
	} else if (river) {
		deep *= 1.0 - UV.x * UV.x;
		edge = smoothstep(0.0, 0.04, 1.0 - abs(UV.x));
	}
	float murk = 1.0 - exp(-deep / CLEAR * 1.8);
	vec3 body = mix(shallow_color, deep_color * 0.6, smoothstep(0.0, 0.9, murk)) * body_glow;
	// Flank of the moved water: > 0 where it faces the camera, so one side of a ring is lighter,
	// the other darker, and the calm water shows between them.
	vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float flank = dot(stir, normalize(eye.xz + vec2(0.0001))) * 1.1;
	body *= 1.0 + (0.5 * (slope.x + slope.y) + flank) * (1.0 - calm);

	// Foam where the water meets something (shore, wall, pillar, hull, swimmer): its width comes
	// and goes with the waves and grows with the wind, on flat shores thin lines run up. White
	// water on rapids.
	float froth = 0.5 + 0.5 * slope.x + 0.3 * slope.y;
	float seam = 0.0;
	if (has_bed && deep < 1.0) {
		float reach = mix(0.12, 0.42, clamp(swell, 0.0, 1.0)) * (1.0 + 1.3 * wind);
		// Seen from afar the seam would be thinner than a pixel.
		reach *= 1.0 + 0.7 * smoothstep(8.0, 45.0, dist);
		seam = smoothstep(0.0, 0.04, deep) * (1.0 - smoothstep(reach * 0.3, reach, deep));
		float line = smoothstep(0.7, 0.97, sin(deep * 17.0 + TIME * 1.3 + froth * 3.0));
		seam = max(seam, line * (1.0 - smoothstep(0.25, 0.7, deep)) * 0.6);
	}
	float white = grade * smoothstep(0.45, 0.85, froth);
	float foam = clamp(seam * smoothstep(0.3, 0.75, froth) * (0.62 + 0.25 * wind) * (1.0 - calm) + white, 0.0, 0.8);
	foam = max(foam, foam_flakes(world.xz, moved.z));

	NORMAL = n;
	ALBEDO = mix(deep_color * 0.5, foam_color, foam);
	ROUGHNESS = mix(0.13, 0.32, calm) + foam * 0.5;
	ALPHA = max(murk, foam) * edge;
	vec3 glow = mix(body, foam_color * 0.22, foam);
	// Moved water may brighten the reflection only softly above the calm surface.
	float calm_f = 0.02 + 0.98 * pow(1.0 - clamp(dot(still, VIEW), 0.0, 1.0), 5.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(nr, VIEW), 0.0, 1.0), 5.0);
	float lift = max(fresnel - calm_f, 0.0);
	fresnel = min(fresnel, calm_f) + lift * 0.12 / (0.12 + lift);
	vec3 dir = reflect(-VIEW, nr);
	vec3 dir_world = (INV_VIEW_MATRIX * vec4(dir, 0.0)).xyz;
	dir_world.y = abs(dir_world.y);
	float flat_view = 1.0 - clamp(dot(nr, VIEW), 0.0, 1.0);
	vec3 sheen = sky_color * sky_glow * flat_view * flat_view * (0.7 + 0.9 * (slope.x + slope.y) + flank);
	sheen = max(sheen, vec3(0.0));
	vec4 city = vec4(0.0);
	float beyond = 1.0;
#ifdef WATER_FULL
	vec4 seen = vec4(0.0);
	if (fresnel > FAINT) {
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		seen = trace(VERTEX, dir, jitter, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, beyond);
		seen *= smoothstep(FAINT, FAINT * 1.6, fresnel);
	}
#endif
	// Before the first picture is taken the textures hold garbage, which no factor of 0 removes.
	if (fresnel > FAINT && beyond > 0.01 && mirror_on > 0.5) {
		city = surroundings(world, dir_world) * beyond * smoothstep(FAINT, FAINT * 1.6, fresnel);
	}
	sheen *= (1.0 - city.a * fresnel) * edge * (1.0 - foam);
	vec3 lights = city.rgb * fresnel * edge * (1.0 - foam);
	// Below real water (0.36), so the violet horizon stays faint.
	SPECULAR = 0.2 * (1.0 - city.a);
#ifdef WATER_FULL
	vec2 bend = n.xy - normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz).xy;
	vec2 uv = clamp(SCREEN_UV + bend * 0.12 * min(deep, 1.0) * (1.0 - calm), 0.001, 0.999);
	// Never drag something in front of the water into it.
	if (depth_at(uv, INV_PROJECTION_MATRIX) > VERTEX.z) {
		uv = SCREEN_UV;
	}
	vec3 below = textureLod(screen_tex, uv, 0.0).rgb;
	seen.a *= 1.0 - foam;
	glow = mix(below, glow, ALPHA) * (1.0 - fresnel * seen.a);
	sheen *= 1.0 - seen.a;
	glow += seen.rgb * fresnel * seen.a * edge;
	ALBEDO *= ALPHA;
	SPECULAR *= (1.0 - seen.a) * edge;
	ALPHA = 1.0;
#endif
	// A faint bright ridge on steep crests of the moved water.
	float crest = smoothstep(0.3, 0.4, length(stir)) * edge * (1.0 - calm);
	EMISSION = glow + sheen + lights + foam_color * crest * 0.04;
}
