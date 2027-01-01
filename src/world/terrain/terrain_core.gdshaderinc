// Shared terrain look (terrain.gdshader, terrain_ghost.gdshader): block patterns (2 px per
// block) mixed per pixel from ground kind, steepness, height and the distance to water and
// streets (TerrainGround). At most three patterns meet in one pixel; where two meet, the higher
// block wins, so stones and blades stick out of the neighbouring ground. From 120 m on only the
// mean colors are left; there ground kinds, steepness, moonlight and broad brightness patches
// carry the picture. Tunnel mouths cut holes (TerrainView.set_portals).

#include "res://src/world/terrain/terrain_portals.gdshaderinc"

// Layer = kind * 2 + variant; color with the height in alpha, and the relief (green up).
uniform sampler2DArray ground_patterns : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_normals : filter_nearest_mipmap_anisotropic, repeat_enable;
// Soft noise: red = value, green and blue = its slope along x and z (0.5 = level).
uniform sampler2D ground_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
// 0 = mean colors only, 1 = one pattern without relief, 2 = all of them, 3 = with mud and forest floor.
uniform int detail = 3;
// Mean color (linear) and brightness of the kinds meadow, earth, gravel, sand, rock, mud, forest floor.
uniform vec3 ground_mean[7];
uniform vec3 ground_tint[7];
uniform vec3 sea_color : source_color = vec3(0.28, 0.35, 0.4);
uniform vec3 moon_color : source_color = vec3(0.91, 0.89, 1.0);
uniform vec3 shade_color : source_color = vec3(0.55, 0.62, 0.95);
uniform vec3 moon_dir = vec3(-0.54, 0.43, -0.72);
// Brightness of the unlit ground: night * gain.
uniform float night = 0.33;
uniform float gain = 2.6;
// Extra color of the ground kinds, full from 12 m height (map editor); 0 = as painted.
uniform float vivid = 0.0;
global uniform vec4 weather;

// Render layers of the cameras behind the mirrored pictures (CityMirror.SEEN).
const uint MIRROR_LAYERS = 0x7FFFu;
const int EARTH = 1;
const int GRAVEL = 2;
const int SAND = 3;
const int ROCK = 4;
// Mud takes the place of the sand at the water, forest floor that of the earth under trees.
// Their patterns lie behind the asphalt.
const int MUD = 5;
const int FLOOR = 6;
const int MUD_LAYER = 9;
const int FLOOR_LAYER = 7;
// Both are drawn low, so the blocks of the meadow would stand through them everywhere.
const float MUD_RAISE = 0.35;
const float FLOOR_RAISE = 0.14;
const float TOP_METERS = 4.0;
const float SIDE_METERS = 8.0;
// Share of the pattern height in the contest of two patterns, and width of the rim.
const float LIFT = 0.55;
const float EDGE = 0.05;
// The patterns fade into their mean colors over this distance (m).
const vec2 FADE = vec2(85.0, 120.0);

varying vec3 wpos;
varying vec3 wnormal;

struct Ground {
	// Color without any light, normal in world space, height of the block 0..1.
	vec3 albedo;
	vec3 normal;
	float height;
	// 1 on the flat sea surface of the terrain mesh.
	float sea;
};

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Not NORMAL in fragment(): that one is turned on back faces, some tiles are wound downward.
	wnormal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

#include "res://src/world/terrain/terrain_shares.gdshaderinc"

vec4 layer(sampler2DArray map, int kind, float variant, vec4 grad, vec2 uv) {
	kind = kind == MUD ? MUD_LAYER : (kind == FLOOR ? FLOOR_LAYER : kind);
	return textureGrad(map, vec3(uv, float(kind * 2) + variant), grad.xy, grad.zw);
}

// Where the patterns are read: from above, and from the side for the rock.
struct Spots {
	vec2 top;
	vec2 side;
	vec4 top_grad;
	vec4 side_grad;
	// Level and rising direction of the plane the rock is laid on.
	vec3 along;
	vec3 up;
	float variant;
};

// Plane for the rock: the nearest of 26 directions, so nothing is drawn out by more than about
// a fifth on any slope. grain (-0.5..0.5) roughens the seams between two planes.
void rock_plane(vec3 n, float grain, out vec3 along, out vec3 up) {
	n += vec3(grain, 0.0, -grain) * 0.12;
	vec3 a = abs(n);
	vec3 q = floor(n / max(a.x, max(a.y, a.z)) + 0.5);
	along = q.xz == vec2(0.0) ? vec3(1.0, 0.0, 0.0) : normalize(vec3(q.z, 0.0, -q.x));
	up = normalize(cross(q, along));
}

// Random value 0..1 of the block at p.
float block_grain(vec2 p) {
	return fract(sin(dot(floor(p / TOP_METERS * 128.0), vec2(41.3, 289.1))) * 43758.5453);
}

Spots ground_spots(vec3 n, float spot) {
	Spots s;
	vec3 dx = dFdx(wpos);
	vec3 dy = dFdy(wpos);
	s.top = wpos.xz / TOP_METERS;
	s.top_grad = vec4(dx.xz, dy.xz) / TOP_METERS;
	float grain = block_grain(wpos.xz);
	rock_plane(n, grain - 0.5, s.along, s.up);
	s.side = vec2(dot(wpos, s.along), -dot(wpos, s.up)) / SIDE_METERS;
	s.side_grad = vec4(dot(dx, s.along), -dot(dx, s.up), dot(dy, s.along), -dot(dy, s.up));
	s.side_grad /= SIDE_METERS;
	s.variant = step(0.5, spot + (grain - 0.5) * 0.08);
	return s;
}

// Pattern or relief of a kind: rock from the side, all others from above.
vec4 read_kind(sampler2DArray map, Spots s, int kind) {
	if (kind == ROCK) {
		return layer(map, kind, s.variant, s.side_grad, s.side);
	}
	return layer(map, kind, s.variant, s.top_grad, s.top);
}

// Relief of a pattern as slope in world space.
vec3 ground_relief(Spots s, int kind) {
	vec2 t = read_kind(ground_normals, s, kind).rg * 2.0 - 1.0;
	if (kind == ROCK) {
		return s.along * t.x + s.up * t.y;
	}
	return vec3(t.x, 0.0, -t.y);
}

// Colors of the three candidates (the third is the rock) from the patterns; the higher block wins.
Ground mix_patterns(vec3 n, ivec3 kind, vec3 share, float spot) {
	Spots s = ground_spots(n, spot);
	float best = max(share.x, max(share.y, share.z));
	vec4 c[3];
	vec3 lift = vec3(-9.0);
	for (int i = 0; i < 3; i++) {
		// A pattern that cannot win anywhere is not read at all.
		if (share[i] + LIFT + EDGE > best) {
			c[i] = read_kind(ground_patterns, s, kind[i]);
			float raise = kind[i] == MUD ? MUD_RAISE : (kind[i] == FLOOR ? FLOOR_RAISE : 0.0);
			c[i].a = min(c[i].a + raise, 1.0);
			lift[i] = share[i] + LIFT * c[i].a;
		}
	}
	vec3 part = max(lift - max(lift.x, max(lift.y, lift.z)) + EDGE, vec3(0.0));
	part /= part.x + part.y + part.z;
	Ground g;
	g.albedo = vec3(0.0);
	g.height = 0.0;
	g.normal = n;
	for (int i = 0; i < 3; i++) {
		if (part[i] > 0.0) {
			g.albedo += c[i].rgb * ground_tint[kind[i]] * part[i];
			g.height += c[i].a * part[i];
			g.normal += detail < 2 ? vec3(0.0) : ground_relief(s, kind[i]) * part[i];
		}
	}
	g.normal = normalize(g.normal);
	return g;
}

// Crags of a rock face: the rock pattern once more, but slabs of several metres, over soft
// hollows. xyz = slope in world space, w = height of the slab.
vec4 rock_crags(vec3 n) {
	if (n.y > 0.93) {
		return vec4(0.0, 0.0, 0.0, 0.5);
	}
	const float SLABS = 52.0;
	const float HOLLOWS = 170.0;
	vec3 along;
	vec3 up;
	rock_plane(n, 0.0, along, up);
	vec2 at = vec2(dot(wpos, along), -dot(wpos, up));
	vec2 dx = vec2(dot(dFdx(wpos), along), -dot(dFdx(wpos), up));
	vec2 dy = vec2(dot(dFdy(wpos), along), -dot(dFdy(wpos), up));
	vec3 slab = vec3(at / SLABS, float(ROCK * 2));
	vec2 slope = (textureGrad(ground_normals, slab, dx / SLABS, dy / SLABS).rg - 0.5) * 3.4;
	vec2 soft = textureGrad(ground_noise, at / HOLLOWS, dx / HOLLOWS, dy / HOLLOWS).gb - 0.5;
	slope -= vec2(soft.x, -soft.y) * 1.2;
	float height = textureGrad(ground_patterns, slab, dx / SLABS, dy / SLABS).a;
	return vec4(along * slope.x + up * slope.y, height);
}

// The two strongest of the four kinds seen from above, and the rock.
ivec3 strongest(vec4 w) {
	int a = w.y > w.x ? 1 : 0;
	int b = 1 - a;
	for (int i = GRAVEL; i <= SAND; i++) {
		if (w[i] > w[a]) {
			b = a;
			a = i;
		} else if (w[i] > w[b]) {
			b = i;
		}
	}
	return ivec3(a, b, ROCK);
}

// Sand right at the water is mud, earth in the forest is forest floor. They turn in single
// blocks, not along a line; only the look, so the grass rule (ground_shares) does not know it.
int local_kind(int kind, float broad, float spot) {
	if (detail < 3 || (kind != SAND && kind != EARTH) || ground_rect.z <= 0.0) {
		return kind;
	}
	float grain = block_grain(wpos.xz);
	if (kind == SAND) {
		float near = texture(ground_near, (wpos.xz - ground_rect.xy) / ground_rect.zw).r;
		return smoothstep(0.52, 0.64, near + (spot - 0.5) * 0.2) > grain ? MUD : SAND;
	}
	float trees = soil_at(wpos.xz + vec2(broad - 0.5, spot - 0.5) * 14.0).y;
	return smoothstep(0.3, 0.7, trees) > grain ? FLOOR : EARTH;
}

vec3 mean_color(ivec3 kind, vec3 share) {
	vec3 part = max(share - max(share.x, max(share.y, share.z)) + 0.3, vec3(0.0));
	part /= part.x + part.y + part.z;
	vec3 mean = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		mean += ground_mean[kind[i]] * ground_tint[kind[i]] * part[i];
	}
	return mean;
}

// Broad patches against the visible repeat, paler ground higher up, extra color (vivid).
vec3 broad_look(vec3 color, float broad, float spot) {
	color *= mix(0.8, 1.2, broad) * mix(0.9, 1.1, spot);
	color *= 1.0 + 0.4 * clamp(wpos.y / 120.0, 0.0, 1.0);
	float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color += (color - vec3(grey)) * vivid * clamp(wpos.y / 12.0, 0.0, 1.0);
	return max(color, vec3(0.0));
}

// Call in fragment() after the portal test (discard is only allowed there); view_dist = distance
// to the camera, layers = CAMERA_VISIBLE_LAYERS. The mirrored pictures get the mean colors.
Ground terrain_ground(vec4 col, float view_dist, uint layers) {
	vec3 n = normalize(wnormal);
	float steep = 1.0 - n.y;
	vec3 broad_at = texture(ground_noise, wpos.xz / 230.0).rgb;
	vec3 spot_at = texture(ground_noise, wpos.zx / 47.0).rgb;
	float broad = broad_at.r;
	float spot = spot_at.r;
	float rock;
	vec4 w = ground_shares(steep, broad, spot, rock);
	ivec3 kind = strongest(w);
	// Hollows and ribs larger than the patterns: they keep hills readable from afar.
	vec2 rough = (broad_at.gb - 0.5) * 0.9 + (spot_at.bg - 0.5) * 1.3;
	vec4 crags = rock_crags(n);
	n = normalize(n - vec3(rough.x, 0.0, rough.y) * (0.15 + 0.4 * steep) * (1.0 - rock) + crags.xyz * rock);
	vec3 share = vec3(w[kind.x], w[kind.y], rock);
	// Only for a kind that can show at all, see mix_patterns.
	float least = max(share.x, max(share.y, share.z)) - LIFT - EDGE;
	kind.x = share.x > least ? local_kind(kind.x, broad, spot) : kind.x;
	kind.y = share.y > least ? local_kind(kind.y, broad, spot) : kind.y;
	float far = layers == MIRROR_LAYERS || detail == 0 ? 1.0 : smoothstep(FADE.x, FADE.y, view_dist);
	if (detail == 1) {
		// Weak devices: only the strongest pattern.
		share *= step(max(share.x, max(share.y, share.z)), share);
	}
	Ground g;
	g.normal = n;
	g.height = 0.5;
	g.albedo = vec3(0.0);
	if (far < 1.0) {
		g = mix_patterns(n, kind, share, spot);
	}
	if (far > 0.0) {
		g.albedo = mix(g.albedo, mean_color(kind, share), far);
		g.normal = normalize(mix(g.normal, n, far));
		g.height = mix(g.height, 0.5, far);
	}
	g.albedo = broad_look(g.albedo, broad, spot) * mix(1.0, mix(0.66, 1.3, crags.w), rock);
	// The mesh marks the flat sea with full steepness (COLOR.a) on a level normal.
	g.sea = clamp(col.a - smoothstep(0.06, 0.2, steep), 0.0, 1.0);
	return g;
}

// The ground under a fixed moon, without real lights. eye = direction to the camera (world).
vec3 terrain_night(Ground g, vec3 eye) {
	vec3 n = normalize(wnormal);
	float moon = max(dot(g.normal, moon_dir), 0.0) / moon_dir.y;
	vec3 shade = shade_color * (0.25 + 0.2 * n.y) + moon_color * 0.62 * min(moon, 2.2);
	shade *= mix(0.72, 1.2, g.height);
	// Rain: darker ground, a cool sheen at a flat angle.
	float wet = smoothstep(0.55, 1.0, weather.x);
	vec3 color = g.albedo * shade * mix(1.0, 0.6, wet);
	float flat_view = pow(1.0 - clamp(dot(g.normal, eye), 0.0, 1.0), 4.0);
	float spark = pow(clamp(dot(reflect(-moon_dir, g.normal), eye), 0.0, 1.0), 24.0);
	color += moon_color * wet * (flat_view * 0.02 + spark * 0.08);
	return mix(color * night * gain, sea_color * 0.2 * gain, g.sea);
}
