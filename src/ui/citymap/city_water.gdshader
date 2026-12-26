shader_type canvas_item;
// Water of the city map from the distance to the shore (CityMapNative.shore).

uniform float ppm = 1.0;
uniform float reach = 40.0;
uniform vec4 water : source_color;
uniform vec4 rim : source_color;
uniform vec4 glow : source_color;
uniform vec4 shore : source_color;

void fragment() {
	float d = (texture(TEXTURE, UV).r * 255.0 - 128.0) / 127.0 * reach;
	float px = d * ppm;
	float inside = smoothstep(-0.7, 0.7, px);
	float depth = max(d, 0.0) / max(5.0, 5.0 / ppm);
	vec3 body = mix(rim.rgb, water.rgb, clamp(0.25 + depth, 0.0, 1.0));
	float halo = 0.5 * exp(min(px, 0.0) / 7.0) * smoothstep(-reach, -reach * 0.6, d);
	float line = 0.8 * (1.0 - smoothstep(0.6, 1.6, abs(px)));
	vec3 col = mix(glow.rgb, body, inside);
	COLOR = vec4(mix(col, shore.rgb, line), max(max(halo, inside), line));
}
