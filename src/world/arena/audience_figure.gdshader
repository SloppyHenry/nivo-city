shader_type spatial;
// Lit per corner: many lamps hang in the hall, and nobody looks closely at these figures.
render_mode diffuse_lambert, specular_disabled, vertex_lighting, shadows_disabled;
// People in the audience of the arena ([AudienceFigure]). COLOR: clothes. INSTANCE_CUSTOM:
// phase of the moves, 1 = seated, how readily the arms go up, height.

uniform vec3 legs : source_color;
uniform vec3 hair[5] : source_color;
uniform vec3 face[5] : source_color;
// Seconds of the show, how much everybody moves (0..1) and 1 while they clap.
uniform float beat_s = 0.0;
uniform float energy = 0.0;
uniform float cheer = 0.0;

const float HIP = 0.8;
const float SEAT = 0.46;
const vec3 SHOULDER = vec3(0.26, 1.3, 0.0);

varying flat float part;
varying vec3 own;
varying vec3 at;
varying flat int look;

void vertex() {
	part = UV.x;
	float along = UV.y;
	vec4 me = INSTANCE_CUSTOM;
	own = NORMAL;
	at = VERTEX;
	look = int(me.x * 97.0);
	float move = energy * (me.y > 0.5 ? 0.25 : 1.0);
	bool arm = part > 2.5;
	if (arm) {
		// Up from hanging: far up for those who like to, a little for everybody clapping.
		float keen = smoothstep(1.0 - move * 0.55, 1.05 - move * 0.55, me.z);
		float wave = sin(beat_s * 6.3 + me.x * 2.0) * 0.18 * move;
		float turn = max(keen * 2.7, cheer * 1.5) + wave;
		float c = cos(turn);
		float s = sin(turn);
		vec3 d = VERTEX - vec3(sign(VERTEX.x) * SHOULDER.x, SHOULDER.yz);
		VERTEX = VERTEX - d + vec3(d.x, d.y * c - d.z * s, d.y * s + d.z * c);
		VERTEX.x -= sign(VERTEX.x) * cheer * along * 0.2;
	}
	if (me.y > 0.5) {
		// Seated: thighs forward, the rest comes down onto the seat.
		if (part < 0.5) {
			float knee = 1.0 - VERTEX.y / HIP;
			VERTEX = vec3(VERTEX.x, SEAT * (1.0 - smoothstep(0.5, 1.0, knee)),
				VERTEX.z - min(knee * 2.0, 1.0) * 0.42);
		} else {
			VERTEX.y -= HIP - SEAT;
		}
	}
	float hop = abs(sin(beat_s * 3.14159 * 1.05 + me.x * 0.9));
	VERTEX.y += part > 0.5 ? hop * 0.07 * move : 0.0;
	VERTEX.x += sin(beat_s * 3.14159 * 1.05 + me.x * 6.283) * 0.05 * move * VERTEX.y;
	VERTEX *= 0.93 + me.w * 0.14;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float glow = 0.0;
	if (part < 0.5) {
		col = legs;
	} else if (part > 1.5 && part < 2.5) {
		// Hair on top, the casing of the monitor below it.
		col = at.y > 1.6 ? hair[look % 5] : legs * 1.5;
		if (own.z < -0.5) {
			// Monitor heads: the front is a dark screen with two eyes and a mouth.
			vec2 p = vec2(abs(at.x), at.y - 1.52);
			bool eye = abs(p.x - 0.065) < 0.022 && abs(p.y - 0.03) < 0.035;
			bool mouth = p.x < 0.05 && abs(p.y + 0.07) < 0.012;
			bool rim = p.x > 0.135 || abs(p.y) > 0.125;
			col = rim ? col : legs * 0.3;
			glow = eye || mouth ? 1.0 : 0.0;
		}
	}
	ALBEDO = col;
	EMISSION = face[(look / 5) % 5] * glow;
	ROUGHNESS = 1.0;
}
