shader_type spatial;
// What the camera sees below the water surface, in one pass over the screen: haze by distance
// and depth, the water line across the picture, the surface from below (bright window
// overhead, dark mirror further out), wandering light patterns on things in the upper metres
// and, at full quality, light shafts. Only drawn while the camera is at or below the surface.
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

#include "res://src/world/terrain/water/underwater_light.gdshaderinc"
#include "res://src/world/terrain/water/waves/water_waves.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.04, 0.13, 0.2, 1.0);
uniform vec4 deep_tint : source_color = vec4(0.01, 0.03, 0.05, 1.0);
uniform vec4 silt : source_color = vec4(0.17, 0.14, 0.09, 1.0);
uniform vec4 window_tint : source_color = vec4(0.42, 0.78, 0.85, 1.0);
uniform vec4 moon_tint : source_color = vec4(0.9, 0.88, 1.0, 1.0);
uniform vec4 night_tint : source_color = vec4(0.05, 0.04, 0.1, 1.0);
uniform vec4 city_warm : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform vec4 city_neon : source_color = vec4(1.0, 0.5, 0.9, 1.0);
// Height of the surface over the camera and the camera's own world position.
uniform float level = 0.0;
// 0 above water, 1 fully below: eased in and out by the script (no hard cut).
uniform float under = 0.0;
// Range of sight: clear in the first metres, about a third lost at 10 m, nearly all at 22 m.
uniform float reach = 15.0;
uniform float reach_power = 2.3;
// Bend of the water line across the picture, as a share of the near plane's half height.
uniform float bend = 0.0;
uniform float near_half = 0.03;
// 1 at full quality: second caustic layer and light shafts.
uniform float full = 1.0;
// Glowing groups of plants (middle and radius; linear colour): patches of light around them.
const int MAX_POOLS = 12;
uniform vec4 pool_at[MAX_POOLS];
uniform vec4 pool_color[MAX_POOLS];
uniform int pool_count = 0;
// 1: false colours of what each pixel hits (checking the surface test).
uniform float debug_view = 0.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

vec3 world_at(vec2 uv, float d, mat4 inv_proj, mat4 inv_view) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Slope of the surface from below: own ripples plus the shared wave field (boats, swimmers).
vec2 surface_slope(vec2 xz, float t) {
	return ripple_slope(xz, t) + field_wave(vec3(xz.x, level, xz.y)).xy;
}

// Height of the shared wave field at xz (m), 0 outside it: the water line follows the waves.
float field_height(vec2 xz) {
	if (wave_info.x < 0.5) {
		return 0.0;
	}
	vec2 uv = (xz - wave_area.xy) / wave_area.z;
	vec2 e = min(uv, 1.0 - uv);
	float fade = smoothstep(0.0, 0.12, min(e.x, e.y));
	float d = level - wave_area.w;
	fade *= smoothstep(-0.55, -0.4, d) * (1.0 - smoothstep(0.1, 0.25, d));
	return fade > 0.0 ? textureLod(wave_map, uv, 0.0).r * fade : 0.0;
}

// Shimmer of the surface seen from below: a wandering light net, coarse and fine, fading out
// where a flat view would make it flicker.
float shimmer(vec2 xz, vec2 slope, float away, float t) {
	vec2 q = xz + slope * 1.5;
	float net = caustics(q * 0.6, t, full, 0.6) * exp(-away / 9.0);
	net += caustic_layer(q * 6.0, vec2(t * 0.3, -t * 0.2), 0.3) * 0.5 * exp(-away / 1.5);
	return net + 0.35 * smoothstep(0.6, 1.3, ripple_height(q * 0.7, t));
}

// Light of the glowing groups on the point p, more on things that are lit already.
vec3 pool_light(vec3 p, vec3 cam, float lum) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < pool_count; i++) {
		vec3 v = (p - pool_at[i].xyz) / pool_at[i].w;
		// Gone with the plants, which sink away right in front of the camera.
		float near = smoothstep(0.9, 2.6, distance(cam, pool_at[i].xyz));
		sum += pool_color[i].rgb * exp(-dot(v, v)) * near;
	}
	return sum * (0.11 + 0.5 * lum);
}

// Their halo in the water along the view ray.
vec3 pool_halo(vec3 cam, vec3 dir, float len) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < pool_count; i++) {
		vec3 to = pool_at[i].xyz - cam;
		float along = clamp(dot(to, dir), 0.0, len);
		vec3 v = (to - dir * along) / (pool_at[i].w * 0.6);
		sum += pool_color[i].rgb * exp(-dot(v, v) - pow(along / reach, reach_power));
	}
	return sum * 0.03;
}

void fragment() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 near_p = world_at(SCREEN_UV, 1.0, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float side = SCREEN_UV.x - 0.5;
	float wobble = ripple_height(near_p.xz, TIME) * 0.4;
	float line = level + field_height(near_p.xz) - bend * near_half * (1.0 - 4.0 * side * side) + wobble * near_half * 0.05;
	float edge = near_half * 0.02;
	float below = smoothstep(line + edge, line - edge, near_p.y) * under;
	if (below <= 0.0) {
		discard;
	}
	float d = texture(depth_tex, SCREEN_UV).r;
	vec3 p = world_at(SCREEN_UV, d, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 ray = p - cam;
	// Silt settles on flat ground; figures, stones and stems keep their own colour.
	vec3 facing = normalize(cross(dFdx(p), dFdy(p)) + vec3(0.0, 1e-9, 0.0));
	float settled = mix(0.25, 1.0, smoothstep(0.5, 0.9, abs(facing.y)));
	float dist = length(ray);
	vec3 dir = ray / max(dist, 0.001);
	float cam_depth = max(level - cam.y, 0.0);
	vec3 scene = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	// Rays going up that end at the drawn surface (or pass it into the sky) see its underside.
	// Compared by height, not by ray length: at a flat angle the mesh lies far ahead of the plane.
	float to_top = dir.y > 0.001 ? (level - cam.y) / dir.y : 1e6;
	bool sky_hit = d <= 0.0000001;
	int kind = 0;
	if (dir.y > 0.001 && (sky_hit || p.y > level - 0.12)) {
		kind = 1;
		vec3 hit = cam + dir * to_top;
		vec2 slope = surface_slope(hit.xz, TIME);
		// The surface itself is drawn opaque from above, so what lies behind it is not on the
		// screen: the window shows night sky, moon glints and blurred city lights from the side
		// where the city lies (soft coloured patches that wander with the ripples).
		vec2 bent = hit.xz + slope * 6.0;
		float window = smoothstep(0.5, 0.78, dir.y + dot(slope, dir.xz) * 0.15);
		float glint = smoothstep(0.92, 1.0, ripple_height(bent * 3.2, TIME * 1.4) * 0.67);
		float rim = smoothstep(0.55, 0.66, dir.y) * (1.0 - smoothstep(0.66, 0.78, dir.y));
		float warm = smoothstep(0.4, 0.9, uw_noise(bent * 0.06 + 3.0));
		float neon = smoothstep(0.55, 0.95, uw_noise(bent * 0.05 - 11.0));
		float shine = shimmer(hit.xz, slope, to_top, TIME);
		vec3 sky = night_tint.rgb * (1.2 + 0.1 * uw_noise(bent * 0.1))
			+ window_tint.rgb * 0.04 * rim + moon_tint.rgb * 0.03 * glint
			+ city_warm.rgb * 0.008 * warm + city_neon.rgb * 0.01 * neon;
		// Light comes in through the window: brighter towards its middle, a soft moon spot,
		// a breath of city light at its rim.
		vec3 moon_dir = normalize(vec3(0.25, 0.95, 0.15));
		float moon = exp(-pow(length(dir - moon_dir) / 0.18, 2.0));
		sky *= 1.0 + 1.2 * smoothstep(0.6, 1.0, dir.y);
		sky += moon_tint.rgb * 0.06 * moon + city_warm.rgb * 0.012 * rim;
		sky += window_tint.rgb * 0.08 * shine;
		// Further out the surface mirrors the lit water below and glitters.
		vec3 mirror = tint.rgb * (0.7 + 0.5 * uw_noise(bent * 0.5)) + window_tint.rgb * 0.13 * shine
			+ city_neon.rgb * 0.03 * neon;
		scene = mix(mirror, sky, window);
		dist = to_top;
	} else if (p.y < level) {
		kind = 2;
		// Lit from above: things in the upper metres catch wandering light, more where lamps
		// already light them; grass and soil turn to silt under water.
		float below_top = level - p.y;
		float wet = smoothstep(0.1, 0.6, below_top);
		float lum = dot(scene, vec3(0.3, 0.5, 0.2));
		float grain = 0.8 + 0.4 * uw_noise(p.xz * 0.6) + 0.08 * sin(p.x * 4.0 + uw_noise(p.xz) * 6.0);
		// Blue-green things (water plants) keep their colour, the rest turns to silt.
		float teal = smoothstep(1.3, 1.8, scene.b / (scene.r + 0.002));
		// Glowing tips, stripes and specks keep their colour too.
		float bright = smoothstep(0.2, 0.5,
			max(scene.r, max(scene.g, scene.b)) - min(scene.r, min(scene.g, scene.b)));
		scene = mix(scene, silt.rgb * grain * (0.6 + lum * 2.0), wet * 0.55 * settled * (1.0 - 0.85 * teal) * (1.0 - bright));
		// Soft moonlight near the eye: ground and figure in the first metres read, the far
		// stays deep (the haze below takes over with distance).
		float near_lit = exp(-pow(dist / 11.0, 2.0)) * (1.0 - bright);
		scene = scene * (1.0 + 1.6 * near_lit)
			+ mix(moon_tint.rgb, window_tint.rgb, 0.5) * 0.012 * near_lit;
		scene += pool_light(p, cam, lum) * (1.0 - bright);
		float c = caustics(p.xz, TIME, full, below_top) * exp(-below_top * 0.3);
		scene *= 1.0 + c * (0.6 + lum * 3.0) * wet * (1.0 - 0.8 * bright);
		scene += window_tint.rgb * c * 0.03 * wet;
	}
	float lost = 1.0 - exp(-pow(dist / reach, reach_power));
	vec3 water = mix(tint.rgb, deep_tint.rgb, clamp(cam_depth / 14.0, 0.0, 1.0));
	water *= 0.75 + 0.45 * clamp(dir.y + 0.4, 0.0, 1.0);
	water *= 1.0 + 0.6 * exp(-cam_depth * 0.5);  // brighter in the upper metres
	water += tint.rgb * 0.25 * clamp(dir.y, 0.0, 1.0) * exp(-cam_depth * 0.3);  // light from above
	// City and neon light falling in from above near the surface: soft coloured patches.
	vec2 far_xz = cam.xz + dir.xz * 6.0;
	float up_glow = clamp(dir.y + 0.3, 0.0, 1.0) * exp(-cam_depth * 0.4);
	water += (city_warm.rgb * 0.015 * smoothstep(0.6, 0.95, uw_noise(far_xz * 0.15 + 3.0))
		+ city_neon.rgb * 0.04 * smoothstep(0.7, 0.95, uw_noise(far_xz * 0.2 - 11.0))) * up_glow;
	water += shafts(cam, dir, TIME, min(dist, 25.0)) * full * moon_tint.rgb * 0.05
		* exp(-cam_depth * 0.15);
	vec3 col = mix(scene * exp(-cam_depth * 0.03), water, lost);
	col += pool_halo(cam, dir, dist);
	col += (hash(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) * (2.0 / 255.0);
	if (debug_view > 0.5) {
		// False colours: surface blue, solid things green, sky red, rest grey.
		col = kind == 1 ? (sky_hit ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.3, 1.0))
			: (kind == 2 ? vec3(0.0, 1.0, 0.2) : vec3(0.4));
	}
	ALBEDO = col;
	ALPHA = below;
}
