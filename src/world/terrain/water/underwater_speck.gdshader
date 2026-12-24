// Drifting specks under water: billboard, gone right in front of the camera (a speck there
// reads as a picture fault) and fading out with distance.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 color : source_color;
uniform float near_gone = 0.5;
uniform float near_full = 1.2;
uniform float far_full = 2.0;
uniform float far_gone = 7.0;
// Every few dozenth speck glows (unshaded, so its colour is its light).
uniform vec4 glow : source_color;
uniform float glow_share = 0.04;

varying float lit;

void vertex() {
	lit = step(fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453), glow_share);
	MODELVIEW_MATRIX = VIEW_MATRIX
		* mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(VERTEX);
	ALBEDO = mix(color.rgb, glow.rgb, lit);
	ALPHA = mix(color.a, 0.8, lit) * smoothstep(near_gone, near_full, d) * (1.0 - smoothstep(far_full, far_gone, d));
}
