class_name ControlsSettings
extends RefCounted
## Steuerungs-Optionen (Sektion „controls"). Reine Daten.

const SECTION: String = "controls"

const DEFAULT_LOOK_SENSITIVITY: float = 1.0
const MIN_LOOK_SENSITIVITY: float = 0.25
const MAX_LOOK_SENSITIVITY: float = 3.0
const DEFAULT_INVERT_Y: bool = false

var _look_sensitivity: float = DEFAULT_LOOK_SENSITIVITY

## Tempo der Kamera zu Fuß (Maus und rechter Stick).
var look_sensitivity: float:
	get:
		return _look_sensitivity
	set(value):
		_look_sensitivity = clampf(value, MIN_LOOK_SENSITIVITY, MAX_LOOK_SENSITIVITY)

## Hoch und runter beim Umsehen vertauschen.
var invert_y: bool = DEFAULT_INVERT_Y


## Schreibt alle Werte dieser Sektion in die ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "look_sensitivity", look_sensitivity)
	cfg.set_value(SECTION, "invert_y", invert_y)


## Liest die Werte. Fehlende oder falsch typisierte Werte ergeben den Default.
func read_from(cfg: ConfigFile) -> void:
	look_sensitivity = ConfigReader.read_float(
		cfg, SECTION, "look_sensitivity", DEFAULT_LOOK_SENSITIVITY
	)
	invert_y = ConfigReader.read_bool(cfg, SECTION, "invert_y", DEFAULT_INVERT_Y)


## Setzt alle Werte auf Default.
func reset() -> void:
	look_sensitivity = DEFAULT_LOOK_SENSITIVITY
	invert_y = DEFAULT_INVERT_Y


## Liefert eine unabhängige Kopie.
func duplicate_settings() -> ControlsSettings:
	var copy := ControlsSettings.new()
	copy.look_sensitivity = look_sensitivity
	copy.invert_y = invert_y
	return copy
