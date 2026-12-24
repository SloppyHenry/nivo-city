// Finish and vinyl over the paint of a tuned car (second pass, CarVinyl): draws the pattern
// and, from metallic up, the finish; other paint is left as it is. Everything is computed in the car's frame (metres, front at -z,
// left at -x) on a small grid, so it stays blocky and runs across doors and hood.
shader_type spatial;
render_mode cull_disabled;

uniform int muster = 0;
// Finish as in the build plan and the colour of the paint below.
uniform int finish = 0;
uniform vec4 grund : source_color = vec4(1.0);
uniform vec4 farbe : source_color = vec4(1.0);
uniform float rau = 0.35;
uniform float metall = 0.1;
// z of front and rear end; y of sill and belt line; z of the windscreen's foot.
uniform vec2 enden = vec2(-2.2, 2.2);
uniform vec2 seite = vec2(0.2, 0.85);
uniform float scheibe = -0.9;
// Dents of a damaged car (PlayerCarDents), same values as on the paint below.
uniform float schaden = 0.0;
uniform vec3 delle_1 = vec3(0.0);
uniform vec3 delle_2 = vec3(0.0);
uniform vec3 delle_3 = vec3(0.0);
uniform mat4 zum_auto = mat4(1.0);
uniform mat4 vom_auto = mat4(1.0);
// Where this mesh sits in the car's frame.
instance uniform vec3 versatz = vec3(0.0);

#include "res://assets/shaders/vehicle_dents.gdshaderinc"
#include "res://assets/shaders/car_coat.gdshaderinc"

const float PIXEL = 0.05;
// N, I, V, O as 5 x 5 bitmaps, one row per int, highest bit left.
const int BUCHSTABEN[20] = {
	17, 25, 21, 19, 17, 4, 4, 4, 4, 4, 17, 17, 17, 10, 4, 14, 17, 17, 17, 14
};

varying vec3 ort;
varying vec3 richtung;

void vertex() {
	ort = VERTEX + versatz;
	richtung = NORMAL;
	if (schaden > 0.0) {
		vec3 p = (zum_auto * vec4(VERTEX, 1.0)).xyz;
		VERTEX = (vom_auto * vec4(dented(p, delle_1, delle_2, delle_3), 1.0)).xyz;
	}
}

float zufall(vec3 c) {
	return fract(sin(dot(c, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float wolke(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(0.0, 1.0, p - i);
	vec4 lo = vec4(zufall(i), zufall(i + vec3(1, 0, 0)), zufall(i + vec3(0, 1, 0)), zufall(i + vec3(1, 1, 0)));
	vec4 hi = vec4(zufall(i + vec3(0, 0, 1)), zufall(i + vec3(1, 0, 1)), zufall(i + vec3(0, 1, 1)), zufall(i + vec3(1, 1, 1)));
	vec4 z = mix(lo, hi, f.z);
	vec2 y = mix(z.xy, z.zw, f.y);
	return mix(y.x, y.y, f.x);
}

// Two stripes over hood, roof and boot; a thin line along the sides.
float rallye(vec3 q, bool flanke) {
	if (flanke) {
		float h = q.y - seite.y;
		return step(-0.2, h) * step(h, -0.15);
	}
	return step(0.1, abs(q.x)) * step(abs(q.x), 0.35);
}

// One zigzag bolt: t along the car (0..1), h across (0..1).
float blitz(float t, float h) {
	float a = mix(0.95, 0.3, (t - 0.04) / 0.42);
	float b = mix(0.9, 0.25, (t - 0.36) / 0.38);
	float c = mix(0.8, 0.3, (t - 0.64) / 0.33);
	float dick = mix(0.24, 0.06, t);
	float an = 0.0;
	if (t > 0.04 && t < 0.46) { an = max(an, step(abs(h - a), dick)); }
	if (t > 0.36 && t < 0.74) { an = max(an, step(abs(h - b), dick)); }
	if (t > 0.64 && t < 0.97) { an = max(an, step(abs(h - c), dick)); }
	return an;
}

// Tongues from the front: v across the panel, d metres behind the nose. 0, 1 (outer), 2 (core).
float flammen(float v, float d) {
	float zelle = floor(v / 0.25);
	float spitze = 1.0 - abs(fract(v / 0.25) * 2.0 - 1.0);
	float lang = zufall(vec3(zelle, 3.0, 7.0));
	float weit = 0.35 + 0.4 * lang + spitze * (0.7 + 1.5 * lang);
	return step(d, weit) + step(d, weit * 0.55);
}

// NIVO in blocks; u to the right, v down, both counted in letter blocks from the middle.
float schrift(vec2 p) {
	p += vec2(11.5, 2.5);
	int spalte = int(floor(p.x));
	int zeile = int(floor(p.y));
	if (spalte < 0 || spalte >= 23 || zeile < 0 || zeile >= 5 || spalte % 6 == 5) {
		return 0.0;
	}
	int reihe = BUCHSTABEN[(spalte / 6) * 5 + zeile];
	return float((reihe >> (4 - spalte % 6)) & 1);
}

void fragment() {
	vec3 n = normalize(richtung);
	vec3 p = ort - n * 0.01;
	vec3 q = (floor(p / PIXEL) + 0.5) * PIXEL;
	bool flanke = abs(n.x) > 0.6;
	bool haube = !flanke && q.z < scheibe;
	float t = (q.z - enden.x) / (enden.y - enden.x);
	float h = (q.y - seite.x) / (seite.y - seite.x);
	float an = 0.0;
	if (muster == 1) {
		an = rallye(q, flanke);
	} else if (muster == 2) {
		float th = (q.z - enden.x) / (scheibe - enden.x);
		an = flanke ? blitz(t, h) : (haube ? blitz(th, q.x / 0.9 + 0.55) : 0.0);
	} else if (muster == 3) {
		an = q.y > seite.y + 0.2 ? 0.0 : flammen(flanke ? q.y : q.x + 0.1, q.z - enden.x);
	} else if (muster == 4) {
		if (flanke) {
			float u = n.x > 0.0 ? -p.z : p.z;
			an = schrift(vec2(u, mix(seite.x, seite.y, 0.52) - p.y) / 0.07);
		} else if (haube) {
			an = schrift(vec2(-p.x, (enden.x + scheibe) * 0.5 - p.z) / 0.05);
		}
	} else if (muster == 5) {
		float w = wolke(floor(p / 0.1) * 0.31 + 5.0);
		an = step(0.52, w) + step(0.66, w);
	}
	if (an < 0.5) {
		if (finish < 2) {
			discard;
		}
		vec3 blick = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		Coat c = coat(finish, grund.rgb, ort, blick, clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		ALBEDO = c.farbe * (1.0 - 0.75 * schaden);
		EMISSION = c.schein * (1.0 - schaden);
		ROUGHNESS = mix(rau, 0.95, schaden);
		METALLIC = metall * (1.0 - schaden);
	} else {
		vec3 ton = farbe.rgb;
		if (an > 1.5) {
			ton = muster == 3 ? mix(ton, vec3(1.0, 0.8, 0.15), 0.75) : ton * 0.45;
		}
		// Foil: on chrome it stays a plain colour, so the pattern stands out.
		ALBEDO = ton * (1.0 - 0.75 * schaden);
		ROUGHNESS = max(rau, 0.3);
		METALLIC = min(metall, 0.4);
	}
}
