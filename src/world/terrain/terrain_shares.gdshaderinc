// Which ground kind lies where (part of terrain_core.gdshaderinc). The grass follows the same
// rule on the CPU: native/rust/src/ground_mix/shares.rs has to be changed along with it.

// Ground kind per cell (HeightField.Soil) and nearness (0 = street, 0.5 = nothing, 1 = water).
uniform sampler2D ground_soil : hint_default_black, filter_nearest, repeat_disable;
uniform sampler2D ground_near : hint_default_black, filter_linear, repeat_disable;
// xz of the corner and size of both in m; 0 = no map (meadow everywhere).
uniform vec4 ground_rect = vec4(0.0);

// Shares of field, forest and wasteland at p, blended between the cells.
vec3 soil_at(vec2 p) {
	if (ground_rect.z <= 0.0) {
		return vec3(0.0);
	}
	vec2 size = vec2(textureSize(ground_soil, 0));
	vec2 at = (p - ground_rect.xy) / ground_rect.zw * size - 0.5;
	vec2 f = fract(at);
	// Read in the very middle of the four cells: the hardware rounds, and close to a cell
	// border it would take other cells than the shares f belong to (single wrong pixels).
	vec4 kind = floor(textureGather(ground_soil, (at - f + 1.0) / size, 0) * 255.0 + 0.5);
	vec4 part = vec4((1.0 - f.x) * f.y, f.x * f.y, f.x * (1.0 - f.y), (1.0 - f.x) * (1.0 - f.y));
	return vec3(
		dot(part, vec4(equal(kind, vec4(1.0)))),
		dot(part, vec4(equal(kind, vec4(2.0)))),
		dot(part, vec4(equal(kind, vec4(3.0))))
	);
}

// Wanted shares of meadow, earth, gravel, sand; rock = share of the rock face, place = share of
// the forest and nearness here.
vec4 ground_shares(float steep, float broad, float spot, out float rock, out vec2 place) {
	vec2 warp = vec2(broad - 0.5, spot - 0.5) * 14.0;
	vec3 soil = soil_at(wpos.xz + warp);
	float near = 0.5;
	if (ground_rect.z > 0.0) {
		near = texture(ground_near, (wpos.xz - ground_rect.xy) / ground_rect.zw).r;
	}
	place = vec2(soil.y, near);
	float way = smoothstep(0.42, 0.12, near);
	float shore = smoothstep(0.55, 0.8, near + (spot - 0.5) * 0.12);
	float meadow = 1.0 - soil.x - soil.y - soil.z;
	vec4 w;
	w.x = meadow + soil.y * 0.5 + soil.z * 0.1;
	w.y = soil.x * 0.95 + soil.y * 0.5 + soil.z * 0.3;
	w.z = soil.z * 0.7;
	w.w = 0.0;
	// Bare spots, gravel on high ground, earth where the slope gets steeper.
	w.y += smoothstep(0.62, 0.8, spot) * 0.5 + smoothstep(0.03, 0.12, steep) * 0.75;
	w.z += smoothstep(35.0, 110.0, wpos.y + (broad - 0.5) * 40.0) * 0.9;
	// Street sides: trodden earth. Banks: gravel, then sand at the water.
	w = mix(w, vec4(w.x * 0.7, 0.7, 0.25, 0.0), way * 0.8);
	w = mix(w, vec4(0.0, 0.1, 0.45 + steep, 0.75 - steep), shore);
	w = max(w, vec4(0.0));
	rock = smoothstep(0.1, 0.24, steep + (spot - 0.5) * 0.1);
	// Cuts and embankments of streets are dug earth with only some rock.
	rock *= 1.0 - way * 0.65;
	return w / max(w.x + w.y + w.z + w.w, 0.001) * (1.0 - rock);
}
