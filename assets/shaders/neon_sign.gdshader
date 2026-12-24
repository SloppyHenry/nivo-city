// Neon signs, roof letters and billboards on houses (CityNeon): a unit box per sign, the picture
// on both large faces (local z). INSTANCE_CUSTOM: r = picture in the atlas, g = 0 steady or phase
// of a slow swell, b = 1 with a glowing rim, a = strength of the picture. Instance
// color = rim.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
// Place of every picture in the atlas (0..1): x, y, width, height.
uniform vec4 pictures[96];
uniform float energy = 1.2;
uniform float swell = 1.0;
uniform float rim_m = 0.07;

varying flat int picture;
varying flat float level;
varying flat float strength;
varying flat float rim;
varying flat vec2 size_m;
varying vec3 at;
varying vec3 face;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	picture = int(INSTANCE_CUSTOM.r + 0.5);
	float phase = INSTANCE_CUSTOM.g;
	level = 1.0 - swell * step(0.001, phase) * 0.35 * (0.5 + 0.5 * sin(TIME * 0.9 + phase * 40.0));
	rim = INSTANCE_CUSTOM.b;
	strength = INSTANCE_CUSTOM.a;
	size_m = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	at = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 rim_light = srgb_to_linear(COLOR.rgb) * energy * rim;
	if (abs(face.z) < 0.5) {
		if (rim < 0.5) {
			discard;
		}
		ALBEDO = rim_light * 0.35 * level;
	} else {
		vec2 uv = vec2(at.x * sign(face.z) + 0.5, 0.5 - at.y);
		vec4 place = pictures[picture];
		vec4 c = texture(atlas, place.xy + clamp(uv, 0.002, 0.998) * place.zw);
		if (c.a < 0.5) {
			discard;
		}
		vec2 edge = min(uv, 1.0 - uv) * size_m;
		float on_rim = 1.0 - step(rim_m, min(edge.x, edge.y));
		ALBEDO = mix(c.rgb * energy * strength, rim_light, on_rim * rim) * level;
	}
}
