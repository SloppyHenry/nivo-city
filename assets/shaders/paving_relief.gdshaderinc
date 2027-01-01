// Relief of the sidewalk slabs (PavingRelief, native/rust/src/paving): near the camera the joints
// lie really deep (parallax occlusion), further away only the slopes are left. The tops of the
// highest stones stay level with the mesh, so feet, wheels and curbs fit as before.
// Depth of the joints (m; 0 = no parallax), strength of the slopes (0 = no relief at all).
global uniform vec2 paving_relief;
// Height, lean along x and z, gloss of the stone.
uniform sampler2D relief_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;

// Size of one tile (m), depth the slopes are made for (m).
const float PR_TILE = 4.0;
const float PR_SLOPE = 0.03;
const float PR_STEEPEST = 50.0;
// The parallax ends between these distances, the slopes between those (m).
const vec2 PR_NEAR = vec2(7.0, 12.0);
const vec2 PR_FAR = vec2(28.0, 55.0);
// Steps along the view: few from above, more at a flat angle, where the way is long.
const vec2 PR_STEPS = vec2(6.0, 18.0);
// Flattest view and light for which the joints are followed.
const float PR_FLAT = 0.16;
// Water in the joints in rain: up to this height; its gloss.
const float PR_WATER = 0.42;
const float PR_WATER_ROUGH = 0.24;
// The water ends softly (share of the height), or its edge would show as a dotted line.
const float PR_WATER_EDGE = 0.22;
// Light left at the bottom of a joint, and in the shadow of a stone.
const float PR_JOINT = 0.3;
const float PR_SHADOW = 0.2;
// Difference of the roughness from stone to stone.
const float PR_GLOSS = 0.3;
// Lamps mirror less on rough stone than on the smooth ground of before.
const float PR_SPECULAR = 0.3;

struct Paving {
	vec2 at; // place on the stones (m)
	float height;
	vec2 lean;
	float gloss;
	float water;
	float depth; // of the joints here (m)
};

// p = place on the ground (m), look = direction of the view, both in the world.
Paving paving(vec2 p, vec3 look, float far, float rain) {
	Paving s;
	s.at = p;
	s.depth = paving_relief.x * (1.0 - smoothstep(PR_NEAR.x, PR_NEAR.y, far));
	s.water = PR_WATER * rain;
	vec2 dx = dFdx(p) / PR_TILE;
	vec2 dy = dFdy(p) / PR_TILE;
	if (s.depth > 0.0005 && look.y < 0.0) {
		vec2 run = look.xz / max(-look.y, PR_FLAT) * s.depth;
		int steps = int(mix(PR_STEPS.y, PR_STEPS.x, smoothstep(0.15, 0.7, -look.y)));
		float step_h = 1.0 / float(steps);
		float level = 1.0;
		float above = 0.0;
		for (int i = 0; i < steps; i++) {
			float h = textureGrad(relief_tex, (p + run * (1.0 - level)) / PR_TILE, dx, dy).r;
			float under = max(h, s.water) - level;
			if (under >= 0.0) {
				level += step_h * under / max(under + above, 0.0001);
				break;
			}
			above = -under;
			level -= step_h;
		}
		s.at = p + run * (1.0 - clamp(level, 0.0, 1.0));
	}
	vec4 t = textureGrad(relief_tex, s.at / PR_TILE, dx, dy);
	float dry = s.water > 0.0 ? smoothstep(s.water, s.water + PR_WATER_EDGE, t.r) : 1.0;
	s.height = max(t.r, s.water);
	s.lean = (t.gb - 128.0 / 255.0) * 2.0 * PR_STEEPEST * PR_SLOPE * paving_relief.y * dry;
	s.lean *= 1.0 - smoothstep(PR_FAR.x, PR_FAR.y, far);
	s.gloss = (t.a - 0.5) * dry;
	s.water = 1.0 - dry;
	return s;
}

// Light that reaches this place past the stones around it; to = direction of the light.
float paving_shade(Paving s, vec3 to) {
	if (s.depth < 0.0005 || s.height > 0.97) {
		return 1.0;
	}
	vec2 run = to.xz / max(to.y, PR_FLAT) * s.depth * (1.0 - s.height);
	float over = 0.0;
	for (int i = 1; i <= 3; i++) {
		float share = float(i) * 0.3;
		float h = textureLod(relief_tex, (s.at + run * share) / PR_TILE, 1.0).r;
		over = max(over, h - mix(s.height, 1.0, share));
	}
	return mix(1.0, PR_SHADOW, smoothstep(0.02, 0.2, over));
}
