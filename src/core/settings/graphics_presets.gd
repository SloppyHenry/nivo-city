class_name GraphicsPresets
extends RefCounted
## Preset-Tabelle der Grafik-Optionen (Quelle: docs/technik/EINSTELLUNGEN.md).
##
## Reine Datenklasse: Glow, Nebel, FOV und Scanlines werden nie verändert.

const TABLE: Dictionary = {
	SettingsOptions.Preset.LOW:
	{
		"render_height": 270,
		"light_quality": SettingsOptions.Quality.LOW,
		"shadows": SettingsOptions.Shadows.OFF,
		"ssao": false,
		"ssr": false,
		"volumetric_fog": false,
		"view_distance": SettingsOptions.ViewDistance.NEAR,
		"citizen_density": 0.4,
		"traffic_density": 0.4,
	},
	SettingsOptions.Preset.MEDIUM:
	{
		"render_height": 360,
		"light_quality": SettingsOptions.Quality.MEDIUM,
		"shadows": SettingsOptions.Shadows.LOW,
		"ssao": false,
		"ssr": false,
		"volumetric_fog": false,
		"view_distance": SettingsOptions.ViewDistance.MEDIUM,
		"citizen_density": 0.7,
		"traffic_density": 0.7,
	},
	SettingsOptions.Preset.HIGH:
	{
		"render_height": 360,
		"light_quality": SettingsOptions.Quality.HIGH,
		"shadows": SettingsOptions.Shadows.LOW,
		"ssao": true,
		"ssr": false,
		"volumetric_fog": false,
		"view_distance": SettingsOptions.ViewDistance.FAR,
		"citizen_density": 1.0,
		"traffic_density": 1.0,
	},
	SettingsOptions.Preset.ULTRA:
	{
		"render_height": 540,
		"light_quality": SettingsOptions.Quality.ULTRA,
		"shadows": SettingsOptions.Shadows.HIGH,
		"ssao": true,
		"ssr": true,
		"volumetric_fog": true,
		"view_distance": SettingsOptions.ViewDistance.FAR,
		"citizen_density": 1.0,
		"traffic_density": 1.0,
	},
}

const PRESET_ORDER: Array[int] = [
	SettingsOptions.Preset.LOW,
	SettingsOptions.Preset.MEDIUM,
	SettingsOptions.Preset.HIGH,
	SettingsOptions.Preset.ULTRA,
]


## Setzt die Tabellenwerte des Presets und danach graphics.preset.
## Bei CUSTOM bleibt alles unverändert.
static func apply(preset: SettingsOptions.Preset, graphics: GraphicsSettings) -> void:
	if preset == SettingsOptions.Preset.CUSTOM or not TABLE.has(preset):
		return
	var row: Dictionary = TABLE[preset]
	graphics.render_height = int(row["render_height"])
	graphics.light_quality = int(row["light_quality"])
	graphics.shadows = int(row["shadows"])
	graphics.ssao = bool(row["ssao"])
	graphics.ssr = bool(row["ssr"])
	graphics.volumetric_fog = bool(row["volumetric_fog"])
	graphics.view_distance = int(row["view_distance"])
	graphics.citizen_density = float(row["citizen_density"])
	graphics.traffic_density = float(row["traffic_density"])
	graphics.preset = preset


## Ergibt das Preset, dessen Tabellenwerte alle übereinstimmen, sonst CUSTOM.
static func detect(graphics: GraphicsSettings) -> SettingsOptions.Preset:
	for preset: int in PRESET_ORDER:
		if _matches(preset, graphics):
			return preset
	return SettingsOptions.Preset.CUSTOM


static func _matches(preset: int, graphics: GraphicsSettings) -> bool:
	var row: Dictionary = TABLE[preset]
	if graphics.render_height != int(row["render_height"]):
		return false
	if graphics.light_quality != int(row["light_quality"]):
		return false
	if graphics.shadows != int(row["shadows"]):
		return false
	if graphics.ssao != bool(row["ssao"]):
		return false
	if graphics.ssr != bool(row["ssr"]):
		return false
	if graphics.volumetric_fog != bool(row["volumetric_fog"]):
		return false
	if graphics.view_distance != int(row["view_distance"]):
		return false
	if not is_equal_approx(graphics.citizen_density, float(row["citizen_density"])):
		return false
	if not is_equal_approx(graphics.traffic_density, float(row["traffic_density"])):
		return false
	return true
