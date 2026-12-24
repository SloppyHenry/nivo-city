// Finish and vinyl over the paint of a tuned car (second pass, CarVinyl): draws the pattern
// and, from metallic up, the finish; other paint is left as it is. Everything is computed in the car's frame (metres, front at -z,
// left at -x) on a small grid, so it stays blocky and runs across doors and hood.
shader_type spatial;
render_mode cull_disabled;

// Three layers, the last one on top. Kind: 0 none, 1 to 5 a pattern drawn here, 10 a motif of
// the atlas, 11 lettering or a number from it.
uniform int lage_art[3];
uniform vec4 farben[9] : source_color;
uniform sampler2D atlas : filter_nearest, repeat_disable;
// Corner of the motif in the atlas; two pieces of lettering (x, y, width, height); where the
// lettering sits on a motif's side; metres per pixel of lettering on side and hood.
uniform vec4 lage_ecke[3];
uniform vec4 zeichen_1[3];
uniform vec4 zeichen_2[3];
uniform vec4 zeichen_an[3];
uniform float breite = 1.9;
// Finish as in the build plan and the colour of the paint below.
uniform int finish = 0;
uniform vec4 grund : source_color = vec4(1.0);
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
// Size of a motif's side and top in pixels.
const vec2 SEITE = vec2(192.0, 32.0);
const vec2 OBEN = vec2(192.0, 72.0);
// N, I, V, O as 5 x 5 bitmaps, one row per int, highest bit left.
const int BUCHSTABEN[20] = {
	17, 25, 21, 19, 17, 4, 4, 4, 4, 4, 17, 17, 17, 10, 4, 14, 17, 17, 17, 14
};

// Chrome of a rim: it mirrors by its place in the world, so the picture stands still while the
// wheel turns.
uniform bool rad = false;

varying vec3 ort;
varying vec3 spiegel;
varying vec3 richtung;

void vertex() {
	ort = VERTEX + versatz;
	spiegel = rad ? mat3(MODEL_MATRIX) * VERTEX + vec3(0.0, 0.62, 0.0) : ort;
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

float punkt(vec2 p) {
	return floor(texelFetch(atlas, ivec2(p), 0).r * 3.0 + 0.5);
}

bool in_rect(vec2 p, vec2 size) {
	return p.x >= 0.0 && p.y >= 0.0 && p.x < size.x && p.y < size.y;
}

// The two pieces of lettering of layer i side by side; p in pixels from the upper left corner.
float zeichen(int i, vec2 p) {
	vec4 r = zeichen_1[i];
	if (in_rect(p, r.zw)) {
		return punkt(r.xy + p);
	}
	p.x -= r.z + 1.0;
	r = zeichen_2[i];
	return in_rect(p, r.zw) ? punkt(r.xy + p) : 0.0;
}

// Lettering on both sides, read from left to right, and on the hood, read from the front.
float beschriftung(int i, vec3 p, vec3 n, bool flanke, bool haube) {
	vec2 size = vec2(zeichen_1[i].z, zeichen_1[i].w);
	size.x += zeichen_2[i].z > 0.0 ? zeichen_2[i].z + 1.0 : 0.0;
	if (flanke) {
		vec2 at = vec2(n.x > 0.0 ? -p.z : p.z, mix(seite.x, seite.y, 0.52) - p.y);
		return zeichen(i, floor(at / zeichen_an[i].z + size * 0.5));
	}
	if (haube && n.y > 0.3) {
		vec2 at = vec2(-p.x, (enden.x + scheibe) * 0.5 - p.z);
		return zeichen(i, floor(at / zeichen_an[i].w + size * 0.5));
	}
	return 0.0;
}

// A motif as long as the car: its side between sill and belt line, its top over hood, roof and
// boot. The right side is mirrored, lettering on it is not.
float motiv(int i, vec3 p, vec3 n, bool flanke) {
	float je_px = (enden.y - enden.x) / SEITE.x;
	float u = floor((p.z - enden.x) / je_px);
	if (flanke) {
		float hoch = clamp((seite.y - seite.x) / SEITE.y, je_px * 0.85, je_px * 1.15);
		float v = floor(SEITE.y * 0.5 - (p.y - (seite.x + seite.y) * 0.5) / hoch);
		if (!in_rect(vec2(u, v), SEITE)) {
			return 0.0;
		}
		vec2 z = vec2(u, v) - zeichen_an[i].xy;
		z.x = n.x > 0.0 ? zeichen_1[i].z - 1.0 - z.x : z.x;
		float schild = in_rect(z, zeichen_1[i].zw) ? punkt(zeichen_1[i].xy + z) : 0.0;
		return schild > 0.0 ? schild : punkt(lage_ecke[i].xy + vec2(u, v));
	}
	// Bumpers and tail: the top would only leave streaks there.
	bool stirn = abs(n.z) > 0.6 && (p.z < enden.x + 0.3 || p.z > enden.y - 0.3);
	float v = floor(OBEN.y * 0.5 - p.x / (breite / OBEN.y));
	if (stirn || !in_rect(vec2(u, v), OBEN)) {
		return 0.0;
	}
	return punkt(lage_ecke[i].xy + vec2(u, SEITE.y + v));
}

// The patterns of the first version: 0 = paint, 1 = main colour, 2 = second tone.
float altes_muster(int muster, vec3 p, vec3 q, vec3 n, bool flanke, bool haube) {
	float t = (q.z - enden.x) / (enden.y - enden.x);
	float h = (q.y - seite.x) / (seite.y - seite.x);
	if (muster == 1) {
		return rallye(q, flanke);
	}
	if (muster == 2) {
		float th = (q.z - enden.x) / (scheibe - enden.x);
		return flanke ? blitz(t, h) : (haube ? blitz(th, q.x / 0.9 + 0.55) : 0.0);
	}
	if (muster == 3) {
		return q.y > seite.y + 0.2 ? 0.0 : flammen(flanke ? q.y : q.x + 0.1, q.z - enden.x);
	}
	if (muster == 4 && flanke) {
		float u = n.x > 0.0 ? -p.z : p.z;
		return schrift(vec2(u, mix(seite.x, seite.y, 0.52) - p.y) / 0.07);
	}
	if (muster == 4) {
		return haube ? schrift(vec2(-p.x, (enden.x + scheibe) * 0.5 - p.z) / 0.05) : 0.0;
	}
	float w = wolke(floor(p / 0.1) * 0.31 + 5.0);
	return step(0.52, w) + step(0.66, w);
}

// Colour of the top layer that is not empty here; false = bare paint.
bool folie(vec3 p, vec3 n, out vec3 ton) {
	vec3 q = (floor(p / PIXEL) + 0.5) * PIXEL;
	bool flanke = abs(n.x) > 0.6;
	bool haube = !flanke && q.z < scheibe;
	for (int i = 2; i >= 0; i--) {
		int art = lage_art[i];
		if (art == 0) {
			continue;
		}
		float an = 0.0;
		if (art == 10) {
			an = motiv(i, p, n, flanke);
		} else if (art == 11) {
			an = beschriftung(i, p, n, flanke, haube);
		} else {
			an = altes_muster(art, p, q, n, flanke, haube);
		}
		if (an < 0.5) {
			continue;
		}
		if (art >= 10) {
			ton = farben[i * 3 + int(an) - 1].rgb;
			return true;
		}
		ton = farben[i * 3].rgb;
		if (an > 1.5) {
			ton = art == 3 ? mix(ton, vec3(1.0, 0.8, 0.15), 0.75) : ton * 0.45;
		}
		return true;
	}
	return false;
}

void fragment() {
	vec3 n = normalize(richtung);
	vec3 ton = vec3(0.0);
	if (folie(ort - n * 0.01, n, ton)) {
		// Foil: on chrome it stays a plain colour, so the pattern stands out.
		ALBEDO = ton * (1.0 - 0.75 * schaden);
		ROUGHNESS = max(rau, 0.3);
		METALLIC = min(metall, 0.4);
	} else {
		if (finish < 1) {
			discard;
		}
		vec3 blick = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		Coat c = coat(finish, grund.rgb, spiegel, blick, clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		ALBEDO = c.farbe * (1.0 - 0.75 * schaden);
		EMISSION = c.schein * (1.0 - schaden);
		ROUGHNESS = mix(rau, 0.95, schaden);
		METALLIC = metall * (1.0 - schaden);
	}
}
