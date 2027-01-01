shader_type canvas_item;
// View through an eyepiece: a round picture in the dark, blurred while it is out of focus.

uniform sampler2D picture : source_color, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
uniform float picture_aspect = 1.5;

const float RADIUS = 0.46;
const float EDGE = 0.012;
const float WIDEST = 5.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float far = length(p);
	vec2 at = p / (2.0 * RADIUS) / vec2(picture_aspect, 1.0) + 0.5;
	// Air that trembles a little.
	at += vec2(sin(TIME * 1.7 + p.y * 9.0), cos(TIME * 1.3 + p.x * 9.0)) * 0.0012;
	vec3 seen = textureLod(picture, at, blur * WIDEST).rgb;
	float open = 1.0 - smoothstep(RADIUS - EDGE, RADIUS, far);
	float shade = 1.0 - 0.35 * smoothstep(RADIUS * 0.6, RADIUS, far);
	COLOR = vec4(seen * open * shade, 1.0);
}
