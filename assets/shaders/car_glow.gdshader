// Soft glow around the lamps of all cars (CarLight): one quad per lamp, which finds its place in
// the same texture as the light on the road. Nine lamps per car.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled,
	shadows_disabled, skip_vertex_transform;

#include "res://assets/shaders/car_light.gdshaderinc"

const int LAMPS = 9;

varying vec3 glow;

void vertex() {
	int size = int(car_light_grid.z);
	int car = INSTANCE_ID / LAMPS;
	int lamp = INSTANCE_ID % LAMPS;
	glow = vec3(0.0);
	VERTEX = vec3(0.0);
	if (size > 0 && car < int(cl_texel(0).w)) {
		int at = CL_HEAD + size * size * CL_CELL_TEXELS + car * CL_CAR_TEXELS;
		vec4 place = cl_texel(at);
		vec4 ends = cl_texel(at + 1);
		vec4 head = cl_texel(at + 2);
		vec4 signs = cl_texel(at + 3);
		float side = lamp % 2 == 0 ? -1.0 : 1.0;
		vec3 q;
		float wide;
		float facing = 1.0;
		if (lamp < 2) {
			q = vec3(side * place.w, head.w, ends.z);
			glow = head.rgb * 0.5;
			wide = 0.75;
		} else if (lamp < 4) {
			q = vec3(side * place.w, head.w + 0.1, -ends.w);
			glow = cl_texel(0).rgb * signs.w * 0.55;
			wide = 0.3 + 0.35 * signs.w;
			facing = -1.0;
		} else if (lamp < 8) {
			bool back = lamp > 5;
			q = vec3(side * (place.w + 0.12), head.w, back ? -ends.w : ends.z);
			glow = cl_texel(1).rgb * (side < 0.0 ? signs.x : signs.y) * 0.6;
			wide = 0.5;
			facing = back ? -1.0 : 1.0;
		} else {
			q = vec3(0.0, CL_ROOF, 0.0);
			glow = cl_texel(2).rgb * (signs.z > 0.0 ? 0.9 : 0.0);
			wide = 1.3;
			facing = 0.0;
		}
		vec3 front = vec3(ends.x, 0.0, ends.y);
		vec3 right = vec3(-ends.y, 0.0, ends.x);
		vec3 world = place.xyz + right * q.x + vec3(0.0, q.y, 0.0) + front * q.z;
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
		float towards = dot(eye, front) * facing;
		if (facing == 0.0) {
			float turn = dot(eye.xz, front.xz * cos(signs.z * TAU) + right.xz * sin(signs.z * TAU));
			glow *= 0.25 + pow(abs(turn), 8.0);
		} else {
			glow *= smoothstep(0.0, 0.7, towards);
		}
		// A little before the body, so the lamp itself does not cut it.
		vec3 view = (VIEW_MATRIX * vec4(world + eye * 0.25, 1.0)).xyz;
		VERTEX = view + vec3((UV - vec2(0.5)) * wide * 2.0, 0.0);
	}
}

void fragment() {
	float d = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	float soft = (1.0 - d) * (1.0 - d);
	ALBEDO = glow * (soft * soft * 0.8 + soft * 0.2);
}
