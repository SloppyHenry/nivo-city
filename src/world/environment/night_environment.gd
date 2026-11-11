class_name NightEnvironment
extends WorldEnvironment
## Nachthimmel, Glow, Nebel und Bildanpassungen.
##
## Wendet die Grafik- und Anzeige-Optionen bei jedem [signal Settings.changed] an.
## Basiswerte sind Konstanten und werden ab Phase 2 gegen das Mockup kalibriert.

const BASE_GLOW_INTENSITY: float = 0.8
const GLOW_THRESHOLD: float = 0.9
## Bei Standard-Nebel 0.4 ergibt das 0.0085 wie im Mockup.
const MAX_FOG_DENSITY: float = 0.02125
const AMBIENT_ENERGY: float = 0.4
const VOLUMETRIC_DENSITY: float = 0.02


## Environment anlegen, Signale verbinden und die Optionen anwenden.
func _ready() -> void:
	environment = _create_environment()
	Settings.changed.connect(_on_settings_changed)
	apply_settings()


## Nachthimmel, Umgebungslicht, Glow, Nebel und Anpassungsfilter.
func _create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NeonPalette.NIGHT_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.AMBIENT
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = NeonPalette.FOG
	env.volumetric_fog_albedo = NeonPalette.FOG
	env.volumetric_fog_density = VOLUMETRIC_DENSITY
	env.adjustment_enabled = true
	return env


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
	env.fog_density = graphics.fog * MAX_FOG_DENSITY
	env.volumetric_fog_enabled = graphics.volumetric_fog
	env.ssao_enabled = graphics.ssao
	env.ssr_enabled = graphics.ssr
	env.adjustment_brightness = display.brightness
	env.adjustment_contrast = display.contrast
	env.adjustment_saturation = display.saturation
