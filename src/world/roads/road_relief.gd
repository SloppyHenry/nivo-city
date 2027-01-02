class_name RoadRelief
extends RefCounted
## Light relief of the carriageway ([code]road_relief.gdshaderinc[/code]): grain, patches, tar
## joints and covers stand out in every light, the asphalt is anthracite instead of black. Slopes
## and gloss only, no depth.

const PARAMETER := &"road_relief"


## On unless the option `light_quality` is at its lowest; changes with it.
static func follow_settings() -> void:
	if not Settings.changed.is_connected(_on_settings):
		Settings.changed.connect(_on_settings)
	_on_settings(&"graphics")


static func wanted(quality: SettingsOptions.Quality) -> bool:
	return quality != SettingsOptions.Quality.LOW


static func _on_settings(section: StringName) -> void:
	if section == &"graphics":
		use(wanted(Settings.data.graphics.light_quality))


static func use(on: bool) -> void:
	RenderingServer.global_shader_parameter_set(PARAMETER, 1.0 if on else 0.0)
