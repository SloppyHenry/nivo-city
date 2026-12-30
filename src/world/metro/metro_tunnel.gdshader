shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
// Tunnel in the dark: only a few lamps on its walls light it, besides the head lamps of the
// trains. Rust gives the place in the tunnel (`skin.rs`): across, above the rail top, way along
// and heading there, all in m and rad. Lamps, exit plates and signals are at the same places as
// their models: right and left in turn, a signal before each station.

uniform sampler2D tile : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// 0 a tile, 1 lamp, 2 exit plate, 3 signal.
uniform int glows = 0;
uniform vec3 lamp : source_color = vec3(1.0);
uniform vec3 escape : source_color = vec3(0.2, 1.0, 0.5);
uniform vec3 stop : source_color = vec3(1.0, 0.2, 0.1);
uniform float energy = 5.0;
uniform float dark = 0.05;
// 0 without flashing lights (setting): a failing lamp then only burns dimly.
uniform float flicker = 1.0;
// Even light of the stations and how far it fades before (inside) and behind their openings, in
// m; the same as `MetroLight`, which lights figures and trains.
uniform float even = 0.26;
uniform float inwards = 3.0;
uniform float spill = 17.0;
// Number of the track and length of its tunnel in m.
instance uniform float track = 0.0;
instance uniform float whole = 64.0;
// 1 where the tunnel opens into a station, at its begin and end.
instance uniform vec2 mouths = vec2(0.0);
// 1 for the track bed of a station; `whole` is the length of the station then.
instance uniform float station = 0.0;

const float LAMPS = 12.0;
const float EXITS = 48.0;
const float SIGNAL = 11.0;
// Signals and exit plates only tint the wall around them.
const float SPOT = 0.35;
const float SPOT_REACH = 4.5;
// The lamps of the tunnel take over from the station within this way (m).
const float TAKE_OVER = 9.0;
// Light that dust and walls throw back: how far it reaches around edges and what always comes.
const float WRAP = 0.35;
const float BOUNCE = 0.12;

varying vec4 at;

void vertex() {
	at = CUSTOM0;
}

float dice(float i) {
	return fract(sin(i * 12.9898 + track * 78.233) * 43758.5453);
}

// How bright lamp `i` burns: some are broken, a few flicker.
float burns(float i) {
	float d = dice(i);
	if (d < 0.14) {
		return 0.0;
	}
	if (d < 0.24) {
		float beat = step(0.35, dice(i + floor(TIME * 9.0) * 0.37)) * step(0.2, fract(TIME * 0.23 + d * 9.0));
		return mix(0.35, 0.15 + 0.85 * beat, flicker);
	}
	return 1.0;
}

float right_or_left(float i) {
	return mod(i, 2.0) < 0.5 ? 1.0 : -1.0;
}

// Light of a lamp at `from` on a surface at `p` that faces `n`.
float falls(vec3 from, vec3 p, vec3 n, float reach) {
	vec3 way = from - p;
	float d2 = dot(way, way);
	float facing = max(dot(n, way) / sqrt(max(d2, 1e-4)), 0.0) * 0.9 + 0.1;
	float fade = max(1.0 - d2 / (reach * reach), 0.0);
	return facing * fade * fade / (1.0 + 0.55 * d2);
}

// Share of the light of a station `beyond` m behind its opening.
float share(float beyond) {
	float t = clamp((spill - beyond) / (spill + inwards), 0.0, 1.0);
	return t * t;
}

// The same from one opening on a surface that faces it by `facing`; floor and ceiling (`flat_on`)
// get a little more.
float from_mouth(float beyond, float facing, float flat_on) {
	float inside = smoothstep(0.0, 5.0, beyond);
	return min(share(beyond) * (1.0 + inside * (0.35 * facing + 0.3 * flat_on)), 1.0);
}

// Light without lamps: that of the stations, and what is left in the dark between them.
vec3 even_at(vec3 p, vec3 n) {
	float lit = share(-min(p.z, whole - p.z));
	if (station < 0.5) {
		lit = mouths.x * from_mouth(p.z, -n.z, abs(n.y));
		lit = max(lit, mouths.y * from_mouth(whole - p.z, n.z, abs(n.y)));
	}
	return mix(vec3(dark), lamp * even, lit);
}

vec3 lamps_at(vec3 p, vec3 n) {
	vec3 sum = vec3(0.0);
	float near = floor(p.z / LAMPS);
	for (float i = near - 1.0; i <= near + 1.0; i += 1.0) {
		if (i >= 0.0 && (i + 0.5) * LAMPS < whole) {
			vec3 from = vec3(4.2 * right_or_left(i), 3.55, (i + 0.5) * LAMPS);
			sum += lamp * energy * burns(i) * falls(from, p, n, 11.0);
		}
	}
	float e = floor(p.z / EXITS);
	if ((e + 0.5) * EXITS < whole) {
		vec3 from = vec3(4.25 * right_or_left(e), 3.5, (e + 0.5) * EXITS);
		sum += escape * SPOT * falls(from, p, n, SPOT_REACH);
	}
	sum += stop * SPOT * falls(vec3(-4.1, 3.42, SIGNAL), p, n, SPOT_REACH);
	sum += stop * SPOT * falls(vec3(4.1, 3.42, whole - SIGNAL), p, n, SPOT_REACH);
	vec2 ends = smoothstep(0.0, TAKE_OVER, vec2(p.z, whole - p.z));
	return sum * mix(1.0, ends.x, mouths.x) * mix(1.0, ends.y, mouths.y);
}

void fragment() {
	if (glows > 0) {
		ALBEDO = vec3(0.05);
		float on = glows == 1 ? burns(floor(at.z / LAMPS)) : 1.0;
		vec3 color = glows == 1 ? lamp : (glows == 2 ? escape : stop);
		EMISSION = color * mix(0.04, glows == 1 ? 1.8 : 1.1, on);
	} else {
		vec3 base = texture(tile, UV).rgb;
		vec3 bump = texture(relief, UV).xyz * 2.0 - 1.0;
		bump.z = sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.0));
		vec3 n = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * bump.z);
		vec3 world = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
		float c = cos(at.w);
		float s = sin(at.w);
		// Across, up and along the tunnel.
		vec3 own = vec3(c * world.z - s * world.x, world.y, c * world.x + s * world.z);
		NORMAL = n;
		ALBEDO = base;
		ROUGHNESS = 1.0;
		EMISSION = base * even_at(at.xyz, own);
		if (station < 0.5) {
			EMISSION += base * lamps_at(at.xyz, own);
		}
	}
}

// Head lamps of the trains and lamps of the stations.
void light() {
	float soft = clamp((dot(NORMAL, LIGHT) + WRAP) / (1.0 + WRAP), 0.0, 1.0);
	DIFFUSE_LIGHT += mix(BOUNCE, 1.0, soft) * ATTENUATION * LIGHT_COLOR / PI;
}
