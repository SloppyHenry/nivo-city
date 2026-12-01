class_name SettingsData
extends RefCounted
## Bündelt die Einstellungs-Sektionen und liest/schreibt sie als ConfigFile.

var display: DisplaySettings = DisplaySettings.new()
var graphics: GraphicsSettings = GraphicsSettings.new()
var audio: AudioSettings = AudioSettings.new()
var network: NetworkSettings = NetworkSettings.new()
var controls: ControlsSettings = ControlsSettings.new()


## Erzeugt eine neue ConfigFile mit allen Sektionen.
func to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	display.write_to(cfg)
	graphics.write_to(cfg)
	audio.write_to(cfg)
	network.write_to(cfg)
	controls.write_to(cfg)
	return cfg


## Liest eine ConfigFile und ergibt eine Instanz mit den gelesenen Werten.
static func from_config(cfg: ConfigFile) -> SettingsData:
	var data := SettingsData.new()
	data.display.read_from(cfg)
	data.graphics.read_from(cfg)
	data.audio.read_from(cfg)
	data.network.read_from(cfg)
	data.controls.read_from(cfg)
	return data
