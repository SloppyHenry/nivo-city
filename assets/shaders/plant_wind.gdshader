// Neon Pixel City – gemeinsamer Pflanzen-Shader (Gras, Blumen, Büsche, Baumkronen), A2.1.
// Port von neonpixel-gras pflanzen_wind.gdshader; globale Uniforms plant_wind /
// plant_touch_0..7 werden in project.godot [shader_globals] deklariert und von
// PlantMotion zur Laufzeit gesetzt.
// Biegt Voxel-Pflanzen per Vertex: Wind (globale Böen) + Berührung (Spieler, NPCs, Autos).
// Gewicht = Höhe über dem Mesh-Ursprung / biege_hoehe (Fuß bleibt stehen, Spitze biegt am stärksten).
// Funktioniert auch für MultiMesh (MODEL_MATRIX enthält die Instanz-Transformation).
shader_type spatial;
render_mode depth_draw_opaque;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float roughness = 0.9;
uniform float bend_height = 0.3;      // m, aus Extra `biege_hoehe_m`
uniform float stiffness = 1.0;        // aus Extra `steifheit` (größer = steifer)
uniform float wind_factor = 1.0;      // pro Pflanzenart dämpfen (Baumkronen ~0.3)

// Globale Parameter – PlantMotion setzt sie zur Laufzeit.
global uniform vec4 plant_wind;       // xy = Richtung (Welt XZ), z = Stärke 0..1, w = Böen-Tempo
global uniform vec4 plant_touch_0;    // xyz = Position, w = Radius (0 = aus)
global uniform vec4 plant_touch_1;
global uniform vec4 plant_touch_2;
global uniform vec4 plant_touch_3;
global uniform vec4 plant_touch_4;
global uniform vec4 plant_touch_5;
global uniform vec4 plant_touch_6;
global uniform vec4 plant_touch_7;

vec2 push_of(vec4 t, vec3 world_pos) {
	if (t.w <= 0.0) return vec2(0.0);
	vec2 r = world_pos.xz - t.xz;
	float d = length(r);
	float height = clamp(1.0 - abs(world_pos.y - t.y) / (t.w + bend_height), 0.0, 1.0);
	float f = clamp(1.0 - d / t.w, 0.0, 1.0);
	return (r / max(d, 0.001)) * f * f * height;
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = clamp(VERTEX.y / max(bend_height, 0.01), 0.0, 1.0);
	w *= w;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.73 + origin.z * 0.41;
	float t = TIME * max(plant_wind.w, 0.1);
	float gust = sin(t + phase) * 0.5 + 0.5;
	gust = gust * 0.7 + sin(t * 2.7 + phase * 3.0) * 0.15 + sin(t * 6.1 + world_pos.x * 4.0) * 0.05;
	vec2 wind = normalize(plant_wind.xy + vec2(0.0001)) * plant_wind.z * gust * wind_factor;
	vec2 push = push_of(plant_touch_0, world_pos) + push_of(plant_touch_1, world_pos)
		+ push_of(plant_touch_2, world_pos) + push_of(plant_touch_3, world_pos)
		+ push_of(plant_touch_4, world_pos) + push_of(plant_touch_5, world_pos)
		+ push_of(plant_touch_6, world_pos) + push_of(plant_touch_7, world_pos);
	float pl = length(push);
	if (pl > 1.0) push /= pl;
	vec2 off = (wind * 0.35 + push * 0.8) * bend_height * w / max(stiffness, 0.1);
	world_pos.xz += off;
	world_pos.y -= dot(off, off) / max(bend_height, 0.01) * 0.5;   // Spitze sinkt beim Biegen leicht
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	EMISSION = emission * emission_energy;
}
