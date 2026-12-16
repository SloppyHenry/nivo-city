// Car low beam as a light volume: one box per car (MultiMesh) in the car frame,
// in front of the lamps. For every pixel the box covers, the shader reads the
// scene depth, rebuilds the surface point behind it (road, kerb, wall, tree)
// and adds the light of the two headlamps on that point. Surfaces facing the
// lamps get more light than the grazing road.
// INSTANCE_CUSTOM: r = energy, b = opacity, a = half lamp spacing (m).
// Instance color = light color.
shader_type spatial;
// Back faces without depth test: also works with the camera inside the box
// and lights walls in front of the box's far side.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front,
	fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// Box size in metres; must match VehicleLights.VOLUME_SIZE / VOLUME_DROP.
uniform vec3 box_size = vec3(14.0, 6.0, 18.0);
uniform float box_drop = 0.6;
uniform float lamp_height = 0.65;
// Horizontal cone: full light inside, none outside (radians).
uniform float cone_inner = 0.12;
uniform float cone_outer = 0.75;
// Upper cut-off of the low beam (radians above the lamp axis).
uniform float cut_low = 0.03;
uniform float cut_high = 0.25;
// Scattered light: wide, weak glow around the beam.
uniform float scatter = 0.3;
uniform float scatter_angle = 1.4;
// Light on surfaces at a grazing angle compared to facing ones.
uniform float grazing = 0.35;

varying float energy;
varying float opacity;
varying float lamp_half;
varying mat4 to_box;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	energy = INSTANCE_CUSTOM.r;
	opacity = INSTANCE_CUSTOM.b;
	lamp_half = INSTANCE_CUSTOM.a;
	to_box = inverse(MODEL_MATRIX);
}

// Light of the lamp at lateral offset [lx] on point [p] (car frame, lamps at z = 0).
float lamp(float lx, vec3 p, vec3 n) {
	vec3 d = p - vec3(lx, lamp_height, 0.0);
	float dist = length(d);
	float z = max(d.z, 0.001);
	float a = atan(abs(d.x), z);
	float cone = 1.0 - smoothstep(cone_inner, cone_outer, a);
	cone = cone * cone * (3.0 - 2.0 * cone);
	float halo = scatter * (1.0 - smoothstep(0.0, scatter_angle, a));
	float up = atan(d.y, length(d.xz));
	float cut = 1.0 - smoothstep(cut_low, cut_high, up);
	float steep = 1.0 - smoothstep(0.5, 1.2, -up);
	float reach = 1.0 - smoothstep(box_size.z * 0.1, box_size.z, dist);
	float facing = mix(grazing, 1.0, abs(dot(n, d / max(dist, 0.001))));
	float front = smoothstep(0.0, 0.4, d.z);
	return (cone + halo) * cut * steep * reach * facing * front / (1.0 + 0.25 * dist);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 local = (to_box * vec4(world, 1.0)).xyz;
	if (any(greaterThan(abs(local), vec3(0.5)))) {
		discard;
	}
	// Car frame in metres: x sideways, y above the road, z ahead of the lamps.
	vec3 p = vec3(local.x * box_size.x, (local.y + 0.5) * box_size.y - box_drop,
		(local.z + 0.5) * box_size.z);
	// Surface normal from the rebuilt positions (in box space, unscaled to metres).
	vec3 dx = dFdx(local) * box_size;
	vec3 dy = dFdy(local) * box_size;
	vec3 n = normalize(cross(dx, dy));
	float sum = lamp(-lamp_half, p, n) + lamp(lamp_half, p, n);
	float light = 1.0 - exp(-1.6 * sum);
	// Soft border at the box sides so it never shows as a box.
	vec2 side = abs(local.xy) * 2.0;
	light *= 1.0 - smoothstep(0.7, 1.0, side.x);
	light *= 1.0 - smoothstep(0.8, 1.0, side.y);
	ALBEDO = srgb_to_linear(COLOR.rgb) * light * opacity * energy;
}
