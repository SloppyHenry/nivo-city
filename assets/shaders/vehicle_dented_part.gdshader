// One surface of the player car's GLB once it is damaged: the colours of its original
// material, plus the dents of vehicle_body.gdshader. `zum_auto` maps the part into the car frame.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 farbe : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 leuchten : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float rau = 0.6;
uniform float metall = 0.0;
uniform float schaden = 0.0;
uniform vec3 delle_1 = vec3(0.0);
uniform vec3 delle_2 = vec3(0.0);
uniform vec3 delle_3 = vec3(0.0);
uniform mat4 zum_auto;
uniform mat4 vom_auto;

#include "res://assets/shaders/vehicle_dents.gdshaderinc"
#include "res://assets/shaders/lamp_light.gdshaderinc"

void vertex() {
	vec3 p = (zum_auto * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (vom_auto * vec4(dented(p, delle_1, delle_2, delle_3), 1.0)).xyz;
}

void fragment() {
	ALBEDO = farbe.rgb * (1.0 - 0.75 * schaden);
	EMISSION = leuchten.rgb * (1.0 - smoothstep(0.55, 1.0, schaden));
	EMISSION += ALBEDO * lamp_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ROUGHNESS = mix(rau, 0.95, schaden);
	METALLIC = metall * (1.0 - schaden);
}
