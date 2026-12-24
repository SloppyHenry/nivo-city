// Pixel texture of a flat, axis-aligned room surface, projected from the side it faces.

uniform sampler2D surf_albedo : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D surf_normal : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
// Edge length of one tile in metres; 0 = plain colour.
uniform float surf_tile = 0.0;
// How much of the pattern is left of the tile's mean colour (1 = as painted).
uniform float surf_contrast = 0.6;
uniform vec3 surf_tint : source_color = vec3(1.0);
uniform float surf_relief = 0.5;
// Position of the mesh in its room, so neighbouring wall pieces continue the pattern.
uniform vec3 surf_offset = vec3(0.0);

vec2 surface_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	vec3 q = p + surf_offset;
	if (a.y > a.x && a.y > a.z) {
		return q.xz / surf_tile;
	}
	return vec2(a.x > a.z ? q.z : q.x, -q.y) / surf_tile;
}

vec3 surface_albedo(vec2 uv) {
	vec3 mean = textureLod(surf_albedo, uv, 12.0).rgb;
	return mix(mean, texture(surf_albedo, uv).rgb, surf_contrast) * surf_tint;
}

// Relief in mesh space for the side with normal n.
vec3 surface_normal(vec2 uv, vec3 n) {
	vec2 d = (texture(surf_normal, uv).rg * 2.0 - 1.0) * surf_relief;
	vec3 a = abs(n);
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 b = vec3(0.0, 0.0, -1.0);
	if (a.y <= a.x || a.y <= a.z) {
		t = a.x > a.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 1.0, 0.0);
	}
	return normalize(n + t * d.x + b * d.y);
}
