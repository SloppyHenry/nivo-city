class_name ControlsSettings
extends RefCounted
## Steuerungs-Optionen (Sektion „controls"): mouse and keyboard, gamepad and Steam Deck.
## Reine Daten.

## Button names in the prompts: from the pad in use or a fixed family.
enum Prompts { AUTO, XBOX, PLAYSTATION, NINTENDO, DECK }
## Controller HUD: follows the last used device, always on or never.
enum HudMode { AUTO, ALWAYS, NEVER }

const SECTION: String = "controls"

const DEFAULT_LOOK_SENSITIVITY: float = 1.0
const MIN_LOOK_SENSITIVITY: float = 0.25
const MAX_LOOK_SENSITIVITY: float = 3.0
const DEFAULT_INVERT_Y: bool = false
const DEFAULT_DEADZONE: float = 0.2
const MIN_DEADZONE: float = 0.05
const MAX_DEADZONE: float = 0.4
const DEFAULT_GYRO: bool = false
const DEFAULT_GYRO_SENSITIVITY: float = 1.5
const MIN_GYRO_SENSITIVITY: float = 0.5
const MAX_GYRO_SENSITIVITY: float = 4.0
const DEFAULT_VIBRATION: float = 0.7
const DEFAULT_CAR_ZOOM: float = 1.0
const MIN_CAR_ZOOM: float = 0.6
const MAX_CAR_ZOOM: float = 2.0
const DEFAULT_CAR_RETURN: bool = true

const PROMPTS_VALUES: Array[int] = [
	Prompts.AUTO, Prompts.XBOX, Prompts.PLAYSTATION, Prompts.NINTENDO, Prompts.DECK
]
const PROMPTS_LABELS: PackedStringArray = [
	"Automatisch", "Xbox", "PlayStation", "Nintendo", "Steam Deck"
]
const PAD_HUD_VALUES: Array[int] = [HudMode.AUTO, HudMode.ALWAYS, HudMode.NEVER]
const PAD_HUD_LABELS: PackedStringArray = ["Automatisch", "Immer", "Nie"]

## Camera speed on foot with the mouse.
var look_sensitivity: float = DEFAULT_LOOK_SENSITIVITY:
	set(value):
		look_sensitivity = clampf(value, MIN_LOOK_SENSITIVITY, MAX_LOOK_SENSITIVITY)
## Inverts up and down when looking around with the mouse.
var invert_y: bool = DEFAULT_INVERT_Y
## Camera speed on foot with the right stick.
var pad_look_sensitivity: float = DEFAULT_LOOK_SENSITIVITY:
	set(value):
		pad_look_sensitivity = clampf(value, MIN_LOOK_SENSITIVITY, MAX_LOOK_SENSITIVITY)
## Inverts up and down for the right stick and the gyro.
var pad_invert_y: bool = DEFAULT_INVERT_Y
## Stick dead zone (share of the full deflection that counts as rest).
var pad_deadzone: float = DEFAULT_DEADZONE:
	set(value):
		pad_deadzone = clampf(value, MIN_DEADZONE, MAX_DEADZONE)
## Look around on foot by tilting the pad (pads with motion sensors).
var gyro: bool = DEFAULT_GYRO
var gyro_sensitivity: float = DEFAULT_GYRO_SENSITIVITY:
	set(value):
		gyro_sensitivity = clampf(value, MIN_GYRO_SENSITIVITY, MAX_GYRO_SENSITIVITY)
## Rumble strength 0..1, 0 = off.
var vibration: float = DEFAULT_VIBRATION:
	set(value):
		vibration = clampf(value, 0.0, 1.0)
## Camera distance behind cars and behind large vehicles (factor, [VehicleZoom]).
var car_zoom: float = DEFAULT_CAR_ZOOM:
	set(value):
		car_zoom = clampf(value, MIN_CAR_ZOOM, MAX_CAR_ZOOM)
var big_zoom: float = DEFAULT_CAR_ZOOM:
	set(value):
		big_zoom = clampf(value, MIN_CAR_ZOOM, MAX_CAR_ZOOM)
## While driving, the camera swings back behind the vehicle once one stops looking around.
var car_camera_return: bool = DEFAULT_CAR_RETURN
var prompts: Prompts = Prompts.AUTO
var pad_hud: HudMode = HudMode.AUTO
## Button layout: physical button -> the button whose job it does, changed ones only
## (see [PadBinds]).
var pad_buttons: Dictionary = {}:
	set(value):
		pad_buttons = PadBinds.valid(value)


## Writes all values of this section to the ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	for key: String in _keys():
		cfg.set_value(SECTION, key, get(key))


## Reads the values. Missing or wrongly typed values give the default.
func read_from(cfg: ConfigFile) -> void:
	look_sensitivity = ConfigReader.read_float(
		cfg, SECTION, "look_sensitivity", DEFAULT_LOOK_SENSITIVITY
	)
	invert_y = ConfigReader.read_bool(cfg, SECTION, "invert_y", DEFAULT_INVERT_Y)
	pad_look_sensitivity = ConfigReader.read_float(
		cfg, SECTION, "pad_look_sensitivity", DEFAULT_LOOK_SENSITIVITY
	)
	pad_invert_y = ConfigReader.read_bool(cfg, SECTION, "pad_invert_y", DEFAULT_INVERT_Y)
	pad_deadzone = ConfigReader.read_float(cfg, SECTION, "pad_deadzone", DEFAULT_DEADZONE)
	gyro = ConfigReader.read_bool(cfg, SECTION, "gyro", DEFAULT_GYRO)
	gyro_sensitivity = ConfigReader.read_float(
		cfg, SECTION, "gyro_sensitivity", DEFAULT_GYRO_SENSITIVITY
	)
	vibration = ConfigReader.read_float(cfg, SECTION, "vibration", DEFAULT_VIBRATION)
	car_zoom = ConfigReader.read_float(cfg, SECTION, "car_zoom", DEFAULT_CAR_ZOOM)
	big_zoom = ConfigReader.read_float(cfg, SECTION, "big_zoom", DEFAULT_CAR_ZOOM)
	car_camera_return = ConfigReader.read_bool(
		cfg, SECTION, "car_camera_return", DEFAULT_CAR_RETURN
	)
	prompts = (
		ConfigReader.read_enum(cfg, SECTION, "prompts", Prompts.AUTO, PROMPTS_VALUES) as Prompts
	)
	pad_hud = (
		ConfigReader.read_enum(cfg, SECTION, "pad_hud", HudMode.AUTO, PAD_HUD_VALUES) as HudMode
	)
	pad_buttons = cfg.get_value(SECTION, "pad_buttons", {})


## Resets all values to default.
func reset() -> void:
	var fresh := ControlsSettings.new()
	for key: String in _keys():
		set(key, fresh.get(key))


## Returns an independent copy.
func duplicate_settings() -> ControlsSettings:
	var copy := ControlsSettings.new()
	for key: String in _keys():
		copy.set(key, get(key))
	return copy


## The stored keys, in file order.
static func _keys() -> PackedStringArray:
	return [
		"look_sensitivity",
		"invert_y",
		"pad_look_sensitivity",
		"pad_invert_y",
		"pad_deadzone",
		"gyro",
		"gyro_sensitivity",
		"vibration",
		"car_zoom",
		"big_zoom",
		"car_camera_return",
		"prompts",
		"pad_hud",
		"pad_buttons",
	]
