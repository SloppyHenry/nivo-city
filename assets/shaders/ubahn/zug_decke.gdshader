shader_type spatial;
render_mode unshaded, shadows_disabled;
// LED ceiling of the modern train. UV.x = metres along the train / 8, UV.y = 0..1 across.
// Sheet zug_led_decke.png: 8 strips of 512 x 64 LED. Every movement ends after 60 s, so TIME may wrap at 3600.
uniform sampler2D sheet : source_color, filter_nearest, repeat_enable;
// 0 stars, 1 skyline, 2 water, 3 waves; `fade` goes from picture `before` (0) to `mood` (1).
instance uniform int mood : hint_range(0, 3), instance_index(9) = 0;
instance uniform int before : hint_range(0, 3), instance_index(10) = 0;
instance uniform float fade : hint_range(0.0, 1.0), instance_index(11) = 1.0;
uniform float brightness = 1.0;
const vec2 LED = vec2(512.0, 64.0);

vec4 led(float row, vec2 p) { // p in LED, x and y repeat
	vec2 q = vec2(mod(p.x, 512.0), mod(p.y, 64.0));
	return texelFetch(sheet, ivec2(int(q.x), int(q.y) + int(row) * 64), 0);
}

vec4 strip(float row, vec2 p, float way) { // moved by way LED, passes softly from LED to LED
	float x = p.x - way;
	vec2 a = vec2(floor(x), p.y);
	return mix(led(row, a), led(row, a + vec2(1.0, 0.0)), fract(x));
}

float noise(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 picture(int which, vec2 p, float t) {
	vec3 f;
	if (which == 0) {
		f = led(0.0, p).rgb;
		vec4 s = led(1.0, p);
		float z = noise(vec2(mod(p.x, 512.0), p.y));
		f = mix(f, s.rgb, s.a * (0.72 + 0.28 * sin(TAU * (t * floor(6.0 + z * 9.0) + z))));
		for (int i = 0; i < 3; i++) { // shooting stars, one every 20 s, each 2.4 s long
			float k = float(i);
			float a = (t * 60.0 - 4.0 - k * 20.0) / 2.4;
			if (a > 0.0 && a < 1.0) {
				vec2 head = vec2(60.0 + k * 170.0 + a * 210.0, 10.0 + k * 9.0 + a * 22.0);
				vec2 d = vec2(mod(p.x - head.x + 256.0, 512.0) - 256.0, 0.0);
				d.y = floor(p.y - head.y - d.x * 0.105 + 0.5);
				if (d.x > -95.0 && d.x < 1.0 && abs(d.y) < 6.0) {
					vec4 q = texelFetch(sheet, ivec2(int(351.0 + floor(d.x)), int(480.0 + d.y)), 0);
					f = mix(f, q.rgb, q.a * sin(PI * a));
				}
			}
		}
	} else if (which == 1) {
		f = led(0.0, p + vec2(200.0, 0.0)).rgb * 0.9;
		vec4 a = strip(2.0, p, -512.0 * t);
		f = mix(f, a.rgb, a.a);
		a = strip(3.0, p, -1024.0 * t);
		f = mix(f, a.rgb, a.a);
	} else if (which == 2) {
		float w = sin(TAU * (p.x / 128.0 + t * 6.0)) * 2.0;
		f = led(4.0, p + vec2(0.0, 0.0)).rgb;
		float n = min(strip(5.0, p + vec2(0.0, floor(w)), 256.0 * t).a, strip(5.0, p + vec2(37.0, 29.0), -256.0 * t).a);
		f += vec3(0.15, 0.25, 0.20) * n; // light net below the fish
		vec2 g = vec2(511.0 - mod(p.x, 512.0), p.y + 23.0); // second shoal: mirrored, deeper
		vec4 q = strip(6.0, g + vec2(0.0, floor(1.5 * sin(TAU * (g.x / 64.0 + t * 24.0)) + 0.5)), 512.0 * t);
		f = mix(f, mix(q.rgb, vec3(0.03, 0.15, 0.17), 0.72), q.a);
		q = strip(6.0, p + vec2(0.0, floor(1.4 * sin(TAU * (p.x / 48.0 - t * 40.0)) + 0.5)), 1024.0 * t);
		f = mix(f, q.rgb, q.a);
	} else {
		vec2 u = (floor(p / 4.0) * 4.0 + 2.0) / LED; // blocks of 4 x 4 LED
		float h = 0.5 * sin(TAU * (u.x - t)) + 0.32 * sin(TAU * (2.0 * u.x + 0.6 * u.y + t)) + 0.2 * sin(TAU * (3.0 * u.x - 0.9 * u.y - 2.0 * t));
		h = u.x + 0.35 * u.y + 0.3 * h - t;
		h = floor(fract(h) * 32.0) / 32.0;
		f = texelFetch(sheet, ivec2(int(h * 256.0), 460), 0).rgb;
	}
	return f;
}

void fragment() {
	float t = mod(TIME, 60.0) / 60.0;
	vec2 raw = vec2(UV.x * 512.0, clamp(UV.y, 0.0, 0.9999) * 64.0);
	vec2 p = floor(raw);
	vec3 f = picture(mood, p, t);
	if (fade < 1.0) {
		f = mix(picture(before, p, t), f, fade);
	}
	// single LED dots, only from close up; from afar they melt into the mean brightness
	vec2 e = fract(raw) - 0.5;
	float near = 1.0 - smoothstep(0.16, 0.42, max(fwidth(raw.x), fwidth(raw.y)));
	float dot_light = 1.0 - smoothstep(0.30, 0.52, length(e));
	ALBEDO = f * brightness * mix(1.0, 0.22 + 1.25 * dot_light, near);
}
