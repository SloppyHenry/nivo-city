class_name NightEnvironment
extends WorldEnvironment
## Nachthimmel, Glow, Nebel und Bildanpassungen.
##
## Wendet die Grafik- und Anzeige-Optionen bei jedem [signal Settings.changed] an.
## Basiswerte sind Konstanten und werden ab Phase 2 gegen das Mockup kalibriert.

## Godots Glow ist schwächer als das Mockup-Bloom: dieselbe Eindrucksmenge
## braucht 1,0 statt der Mockup-Stärke 0,8.
const BASE_GLOW_INTENSITY: float = 1.0
## Schwelle vor dem Glow: das Mockup leuchtete ab 0,72; Godot greift früher,
## weil sein Glow-Anteil pro Pixel kleiner ist. 0,5: so greift auch der
## Leuchtkopf in der Übersicht (Fehlerliste 11.C, E3).
const GLOW_THRESHOLD: float = 0.5
## Ausbreitung des Glow: das Mockup-Blur (Radius 0,35) erreicht mehrere Stufen.
## Index 0 entspricht der Stufe 1 von [Environment.glow_levels].
## Ausbreitung: die ersten Stufen sind stärker als die späteren, weil das
## Mockup seinen Blur dicht um die hellen Kerle legt. Stufe 1 von 1,0 auf 0,9
## gedämmt gegen die Überstrahlung der Straße (Fehlerliste 11.C, E1).
const GLOW_LEVELS: PackedFloat32Array = [0.0, 0.9, 0.7, 0.45, 0.3, 0.2]
## Breiter Grundbelag wie beim UnrealBloom-Pass des Mockups. Godot legt den
## Belag aufs ganze Bild – zu breit; 0,35 hellte die Straße über den Korridor
## (Fehlerliste 11.C, E1), darum 0,24.
const GLOW_BLOOM: float = 0.24
## Das Mockup blendet seinen Bloom nach der Tonemap (UnrealBloomPass).
## Godots Glow ist ein mehrstufiges Blur und mischt das Ergebnis standardmäßig
## „Mix“ – das verdunkelt die hellen Kerle. Additiv wie im Mockup.
const GLOW_BLEND_MODE := Environment.GLOW_BLEND_MODE_ADDITIVE
## Tiefen-Nebel statt exponentiellem Nebel: der alte Wert (0,0084 bei 0,4) ließ
## nach 300 m nur 8 % Sicht. Der Nebel steigt von der Kamera bis zur
## Clipping-Ebene ([method ViewRanges.camera_far]) und ist dort voll, wenn
## [code]fog[/code] mindestens 0,4 (Standard) ist; kleinere Werte deckeln ihn.
const FOG_AMOUNT_PER_SETTING: float = 2.5
## Kurve des Tiefen-Nebels (< 1 steigt nah schneller): Stadt-Dunst in einigen
## hundert Metern, ferne Berge bleiben als Silhouette lesbar.
const FOG_DEPTH_CURVE: float = 0.2
## Godot hat kein Hemisphärenlicht. Das Umgebungslicht ist die Summe aus
## Himmelanteil (0,55 wie im Mockup) und der Füllfarbe (0,35 wie im Mockup).
## Die Energie 2,1 hellt die unbeleuchteten Fassaden neben den Laternen auf
## (Fehlerliste 11.C, E2).
const AMBIENT_SKY_ENERGY: float = 0.55
const AMBIENT_FILL_ENERGY: float = 0.35
const AMBIENT_ENERGY: float = 2.1
const VOLUMETRIC_DENSITY: float = 0.02
## ACES wie im Mockup, mit dessen Belichtung 0,9. Das Mockup schneidet seine
## hellen Kerle ab (Basic-Materialien × 2,6 werden weiß); Godots ACES drückt
## dieselben Werte unter 1,0. Die Kerle in „street_lamps“ und „neon_signs“ sind
## deshalb heller als im Mockup – nur so kommt der Glow-Anteil an dessen Wert.
const TONEMODE := Environment.TONE_MAPPER_ACES
const EXPOSURE: float = 0.9
## Position des Monds; das Licht kommt von dort in Richtung Ursprung.
const MOON_DIRECTION := Vector3(-120.0, 95.0, -160.0)
const MOON_ENERGY: float = 0.45
const SHADOW_DISTANCE_LOW: float = 60.0
const SHADOW_DISTANCE_HIGH: float = 140.0
const SKY_SHADER: Shader = preload("res://assets/shaders/night_sky.gdshader")
const MOON_SIZE: float = 0.05
const MOON_GLOW: float = 1.4
## Der Hof um die Scheibe: Richtungswinkel bis auf null und seine Stärke.
const MOON_HALO: float = 0.22
const MOON_HALO_ENERGY: float = 0.35
## Heller Streifen über dem Horizont (Richtungshöhe 0..1), vor dem sich
## Bergkämme als Silhouette abheben.
const HORIZON_WIDTH: float = 0.12

var _moon: DirectionalLight3D


## Environment anlegen, Signale verbinden und die Optionen anwenden.
func _ready() -> void:
	environment = _create_environment()
	_moon = _create_moon()
	add_child(_moon)
	Settings.changed.connect(_on_settings_changed)
	apply_settings()


## Nachthimmel, Umgebungslicht, Glow, Nebel und Anpassungsfilter.
func _create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = _create_sky()
	env.background_color = NeonPalette.NIGHT_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = (
		NeonPalette.hdr(NeonPalette.AMBIENT_SKY, AMBIENT_SKY_ENERGY)
		+ NeonPalette.hdr(NeonPalette.AMBIENT, AMBIENT_FILL_ENERGY)
	)
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = TONEMODE
	env.tonemap_exposure = EXPOSURE
	env.glow_enabled = true
	env.glow_blend_mode = GLOW_BLEND_MODE
	env.glow_hdr_threshold = GLOW_THRESHOLD
	for i: int in GLOW_LEVELS.size():
		env.set_glow_level(i + 1, GLOW_LEVELS[i])
	env.glow_bloom = GLOW_BLOOM
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_depth_curve = FOG_DEPTH_CURVE
	env.fog_light_color = NeonPalette.FOG
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = NeonPalette.FOG
	env.volumetric_fog_density = VOLUMETRIC_DENSITY
	env.adjustment_enabled = true
	return env


## Himmelstextur aus dem Shader: Verlauf, Sterne und Mondscheibe.
func _create_sky() -> Sky:
	var sky := Sky.new()
	sky.sky_material = make_sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	return sky


## Der Shader-Material mit allen Mond-Werten: Scheibe, Hof und kalte Farbe.
static func make_sky_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("sky_color", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("horizon_color", NeonPalette.HORIZON_GLOW)
	mat.set_shader_parameter("horizon_width", HORIZON_WIDTH)
	mat.set_shader_parameter("star_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_direction", MOON_DIRECTION.normalized())
	mat.set_shader_parameter("moon_size", MOON_SIZE)
	mat.set_shader_parameter("moon_energy", MOON_GLOW)
	mat.set_shader_parameter("moon_halo", MOON_HALO)
	mat.set_shader_parameter("moon_halo_energy", MOON_HALO_ENERGY)
	return mat


## Kühles Mondlicht mit Schatten; die Ausrichtung passiert per Transform.
func _create_moon() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "MoonLight"
	light.light_color = NeonPalette.MOON
	light.light_energy = MOON_ENERGY
	# Zwei Schattenstufen statt vier: auf 60 m reicht das, und jede Stufe
	# zeichnet die Gebäudezellen ganz (E5).
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# look_at_from_position() funktioniert erst, wenn die Node im Baum steckt,
	# deshalb die Transform direkt gesetzt.
	light.transform = Transform3D.IDENTITY.looking_at(-MOON_DIRECTION, Vector3.UP)
	return light


## Deckel des Tiefen-Nebels zur Option [code]fog[/code] (0..1).
static func fog_amount(fog: float) -> float:
	return clampf(fog * FOG_AMOUNT_PER_SETTING, 0.0, 1.0)


## Helligkeit usw. liegen in „display“, deshalb bei jeder Sektion anwenden.
func _on_settings_changed(_section: StringName) -> void:
	apply_settings()


## Grafik- und Anzeige-Optionen auf das Environment schreiben.
func apply_settings() -> void:
	var graphics: GraphicsSettings = Settings.data.graphics
	var display: DisplaySettings = Settings.data.display
	var env: Environment = environment
	env.glow_enabled = graphics.glow > 0.0
	env.glow_intensity = BASE_GLOW_INTENSITY * graphics.glow
	env.fog_enabled = graphics.fog > 0.0
	env.fog_density = fog_amount(graphics.fog)
	env.fog_depth_end = ViewRanges.camera_far(graphics.view_distance)
	env.volumetric_fog_enabled = graphics.volumetric_fog
	env.ssao_enabled = graphics.ssao
	env.ssr_enabled = graphics.ssr
	env.adjustment_brightness = display.brightness
	env.adjustment_contrast = display.contrast
	env.adjustment_saturation = display.saturation
	var shadows: int = graphics.shadows
	_moon.shadow_enabled = shadows != SettingsOptions.Shadows.OFF
	var shadow_distance: float = SHADOW_DISTANCE_LOW
	if shadows == SettingsOptions.Shadows.HIGH:
		shadow_distance = SHADOW_DISTANCE_HIGH
	_moon.directional_shadow_max_distance = shadow_distance
