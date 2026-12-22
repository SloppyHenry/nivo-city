class_name SettingsData
extends RefCounted
## Bundles the settings sections and reads/writes them as a ConfigFile.

var display: DisplaySettings = DisplaySettings.new()
var graphics: GraphicsSettings = GraphicsSettings.new()
var audio: AudioSettings = AudioSettings.new()
var network: NetworkSettings = NetworkSettings.new()
var controls: ControlsSettings = ControlsSettings.new()


## Creates a new ConfigFile with all sections.
func to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	display.write_to(cfg)
	graphics.write_to(cfg)
	audio.write_to(cfg)
	network.write_to(cfg)
	controls.write_to(cfg)
	return cfg


## Reads a ConfigFile and returns an instance with the read values.
static func from_config(cfg: ConfigFile) -> SettingsData:
	var data := SettingsData.new()
	data.display.read_from(cfg)
	data.graphics.read_from(cfg)
	# The stored name may be out of date: the values decide which preset is shown.
	data.graphics.preset = GraphicsPresets.detect(data.graphics)
	data.audio.read_from(cfg)
	data.network.read_from(cfg)
	data.controls.read_from(cfg)
	return data
