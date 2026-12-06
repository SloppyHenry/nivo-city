class_name ControlsSettings
extends RefCounted
## Steuerungs-Optionen (Sektion „controls"). Reine Daten.

const SECTION: String = "controls"

const DEFAULT_LOOK_SENSITIVITY: float = 1.0
const MIN_LOOK_SENSITIVITY: float = 0.25
const MAX_LOOK_SENSITIVITY: float = 3.0
const DEFAULT_INVERT_Y: bool = false

var _look_sensitivity: float = DEFAULT_LOOK_SENSITIVITY

## Camera speed on foot (mouse and right stick).
var look_sensitivity: float:
	get:
		return _look_sensitivity
	set(value):
		_look_sensitivity = clampf(value, MIN_LOOK_SENSITIVITY, MAX_LOOK_SENSITIVITY)

## Inverts up and down when looking around.
var invert_y: bool = DEFAULT_INVERT_Y


## Writes all values of this section to the ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "look_sensitivity", look_sensitivity)
	cfg.set_value(SECTION, "invert_y", invert_y)


## Reads the values. Missing or wrongly typed values give the default.
func read_from(cfg: ConfigFile) -> void:
	look_sensitivity = ConfigReader.read_float(
		cfg, SECTION, "look_sensitivity", DEFAULT_LOOK_SENSITIVITY
	)
	invert_y = ConfigReader.read_bool(cfg, SECTION, "invert_y", DEFAULT_INVERT_Y)


## Resets all values to default.
func reset() -> void:
	look_sensitivity = DEFAULT_LOOK_SENSITIVITY
	invert_y = DEFAULT_INVERT_Y


## Returns an independent copy.
func duplicate_settings() -> ControlsSettings:
	var copy := ControlsSettings.new()
	copy.look_sensitivity = look_sensitivity
	copy.invert_y = invert_y
	return copy
