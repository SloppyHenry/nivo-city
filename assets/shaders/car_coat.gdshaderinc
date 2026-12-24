// Finishes of a tuned car that need more than a plain material (car_vinyl.gdshader): metallic
// flakes, pearl that changes colour with the angle, high gloss and chrome. Shiny ones mirror a
// drawn night city instead of the real one: the city has no reflection map, and plain metal
// would only look grey in it.

uniform vec4 himmel : source_color = vec4(0.3, 0.2, 0.6, 1.0);
uniform vec4 dunst : source_color = vec4(0.9, 0.9, 1.0, 1.0);
uniform vec4 strasse : source_color = vec4(0.5, 0.3, 0.2, 1.0);
uniform vec4 licht_warm : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform vec4 licht_kalt : source_color = vec4(0.1, 0.9, 1.0, 1.0);
uniform vec4 licht_pink : source_color = vec4(1.0, 0.2, 0.8, 1.0);

// Edge length of a metal flake (m).
const float FLOCKE = 0.04;

struct Coat {
	vec3 farbe;
	vec3 schein;
};

float coat_zufall(vec3 c) {
	return fract(sin(dot(c, vec3(27.619, 57.583, 11.135))) * 24634.6345);
}

vec3 hue_turned(vec3 c, float turn) {
	const vec3 AXIS = vec3(0.57735);
	float a = turn * TAU;
	return max(c * cos(a) + cross(AXIS, c) * sin(a) + AXIS * dot(AXIS, c) * (1.0 - cos(a)), vec3(0.0));
}

// The drawn city seen in direction r (world): bright haze low in the sky, blocks with lit
// windows in front of it, a dark line and the glow of the street below.
vec3 stadt(vec3 r, vec3 p) {
	if (r.y < 0.0) {
		return mix(vec3(0.05), strasse.rgb * 0.5 + himmel.rgb * 0.7 + 0.12, smoothstep(0.03, 0.35, -r.y));
	}
	vec3 sky = mix(dunst.rgb, himmel.rgb * 0.6, smoothstep(0.05, 0.65, r.y));
	// Flat panels see one direction almost everywhere: the place on the car spreads the houses.
	float um = atan(r.x, r.z) * 5.0 + (p.x + p.z) * 2.5;
	float block = floor(um);
	float hoch = 0.05 + 0.3 * coat_zufall(vec3(block, 1.0, 1.0));
	if (r.y > hoch) {
		return sky;
	}
	vec2 fenster = floor(vec2(um * 6.0, r.y * 24.0));
	float an = step(0.55, coat_zufall(vec3(fenster, 2.0)));
	float ton = coat_zufall(vec3(block, 5.0, 3.0));
	vec3 licht = ton < 0.55 ? licht_warm.rgb : (ton < 0.8 ? licht_kalt.rgb : licht_pink.rgb);
	return mix(himmel.rgb * 0.3, licht, an);
}

// Kind of finish: 1 gloss, 2 metallic, 3 pearl, 4 high gloss, 5 chrome. p: metres in the car's frame, r: mirrored
// view (world), auge: 1 = looked at straight, 0 = along the surface.
Coat coat(int art, vec3 lack, vec3 p, vec3 r, float auge) {
	// The panels are flat and would mirror a single tone: bent a little, the skyline runs along them.
	r = normalize(r + vec3(0.0, (p.y - 0.62) * 1.5 - 0.25 * p.z, 0.0));
	Coat c = Coat(lack, vec3(0.0));
	float rand = 1.0 - auge;
	if (art == 1) {
		// A soft sheen without a picture, so it differs from matt in the dark too.
		c.schein = mix(lack, dunst.rgb, 0.2) * (0.03 + 0.16 * smoothstep(0.35, 1.0, rand));
	} else if (art == 2) {
		vec3 zelle = floor(p / FLOCKE);
		float nah = 1.0 - smoothstep(0.4, 1.2, length(fwidth(p)) / FLOCKE);
		float korn = coat_zufall(zelle);
		// Every flake lies a little differently and flashes at its own angle.
		float blitzt = step(0.95, fract(korn * 7.0 + dot(r, vec3(3.1, 4.3, 2.7))));
		vec3 silber = mix(lack, vec3(1.0), 0.35);
		c.farbe = mix(lack, silber, 0.35) * mix(1.0, 0.65 + 0.7 * korn, nah);
		c.schein = silber * (mix(0.08, blitzt * 0.3, nah) + 0.2 * rand * rand);
	} else if (art == 3) {
		float weg = smoothstep(0.3, 0.85, rand);
		float bunt = (max(lack.r, max(lack.g, lack.b)) - min(lack.r, min(lack.g, lack.b)));
		vec3 schimmer = 0.5 + 0.5 * cos(TAU * (rand * 1.3 + r.y * 0.35 + vec3(0.0, 0.33, 0.67)));
		vec3 gedreht = hue_turned(lack, 0.2 * weg);
		c.farbe = mix(gedreht, mix(lack, schimmer, 0.45), 1.0 - smoothstep(0.05, 0.3, bunt));
		c.schein = mix(gedreht, schimmer, 0.35) * (0.04 + 0.2 * weg);
	} else if (art == 4) {
		// Squared: the haze stays off the colour, only bright things show on it.
		vec3 bild = stadt(r, p);
		c.schein = bild * bild * (0.1 + 0.9 * pow(rand, 2.0));
	} else if (art == 5) {
		c.farbe = lack * 0.35;
		vec3 bild = stadt(r, p);
		// Less violet than the sky: silver has to look like silver.
		bild = mix(vec3(dot(bild, vec3(0.3, 0.6, 0.1))), bild, 0.5);
		c.schein = bild * mix(lack, vec3(1.0), 0.4 + 0.5 * pow(rand, 4.0)) * 0.8;
	}
	return c;
}
