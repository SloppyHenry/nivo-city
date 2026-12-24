shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Soft disc where a beam meets floor or wall. Instance color = light, alpha = brightness.

uniform float strength = 0.55;

void fragment() {
	float away = length(UV * 2.0 - 1.0);
	float disc = 1.0 - smoothstep(0.55, 1.0, away);
	ALBEDO = COLOR.rgb * (COLOR.a * strength * disc);
}
