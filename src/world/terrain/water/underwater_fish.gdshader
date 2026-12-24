shader_type spatial;
// Small fish: a muted blue-silver flank that still reads in the dark haze; a few of them carry
// a glowing stripe along the side (emission only, no light source).
render_mode cull_disabled;

uniform vec4 color : source_color;
uniform vec4 flank : source_color;
uniform vec4 glow : source_color;
uniform float glow_share = 0.15;

varying vec3 local;
varying float lit;

void vertex() {
	local = VERTEX;
	lit = step(fract(sin(float(INSTANCE_ID) * 78.233) * 43758.5453), glow_share);
}

void fragment() {
	ALBEDO = color.rgb;
	METALLIC = 0.6;
	ROUGHNESS = 0.35;
	float stripe = (1.0 - smoothstep(0.004, 0.008, abs(local.y))) * step(local.z, 0.05);
	EMISSION = flank.rgb * 0.22 + glow.rgb * lit * stripe * 0.9;
}
