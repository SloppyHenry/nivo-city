class_name PadDevice
extends RefCounted
## Which gamepad is in use, which button family it belongs to and whether the game runs on a
## Steam Deck (docs/concepts/CONTROLLER.md).

## Button families; the order matches [enum ControlsSettings.Prompts] without AUTO.
enum Family { XBOX, PLAYSTATION, NINTENDO, DECK }

## Device id of key events that a pad press stands in for ([PadHud]); prompts ignore them.
const SYNTH_DEVICE := 9000
const DMI_DIR := "/sys/devices/virtual/dmi/id/"
## DMI product names of the Steam Deck: LCD and OLED model.
const DECK_BOARDS: PackedStringArray = ["Jupiter", "Galileo"]

## The pad that sent input last (-1 = none yet).
static var last_device := -1

static var _deck_host: Variant = null


## true on a Steam Deck (environment, DMI or a connected Deck pad).
static func is_steam_deck() -> bool:
	if _deck_host == null:
		_deck_host = detect_deck(
			OS.get_environment("SteamDeck"), _dmi("sys_vendor"), _dmi("product_name"), []
		)
	return bool(_deck_host) or detect_deck("", "", "", _pad_names())


## Pure decision (testable): Steam sets `SteamDeck=1`; Valve boards Jupiter and Galileo; or a
## pad that calls itself "Steam Deck".
static func detect_deck(env: String, vendor: String, board: String, pads: Array) -> bool:
	if env.strip_edges() == "1":
		return true
	if vendor.strip_edges() == "Valve" and DECK_BOARDS.has(board.strip_edges()):
		return true
	for pad: Variant in pads:
		if str(pad).to_lower().contains("steam deck"):
			return true
	return false


## The family of a pad by its name.
static func family_of(pad_name: String) -> Family:
	var n := pad_name.to_lower()
	if n.contains("steam deck"):
		return Family.DECK
	for word: String in ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "sony"]:
		if n.contains(word):
			return Family.PLAYSTATION
	for word: String in ["nintendo", "switch", "joy-con", "joycon"]:
		if n.contains(word):
			return Family.NINTENDO
	return Family.XBOX


## Family of the pad in use; on a Deck the virtual Steam pad shows the Deck's names.
static func active_family() -> Family:
	var family := Family.XBOX
	if last_device >= 0:
		family = family_of(Input.get_joy_name(last_device))
	if family == Family.XBOX and is_steam_deck():
		return Family.DECK
	return family


## true if the pad in use has motion sensors the game can read itself.
static func has_gyro() -> bool:
	return last_device >= 0 and Input.has_joy_motion_sensors(last_device)


## One line for the settings: "Steam Deck · Gyro über Steam Input", "Kein Controller verbunden".
static func describe() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "Steam Deck (Steam Input aus?)" if is_steam_deck() else "Kein Controller verbunden"
	var device := last_device if pads.has(last_device) else pads[0]
	var pad_name := "Steam Deck" if is_steam_deck() else Input.get_joy_name(device)
	var extra: PackedStringArray = []
	if Input.has_joy_motion_sensors(device):
		extra.append("Gyro")
	elif Input.get_joy_info(device).has("steam_input_index"):
		extra.append("Gyro und Trackpads über Steam Input")
	if Input.has_joy_vibration(device):
		extra.append("Vibration")
	return pad_name if extra.is_empty() else "%s · %s" % [pad_name, ", ".join(extra)]


## First start on a Deck: controller HUD always on, gyro on.
static func apply_first_start(controls: ControlsSettings) -> void:
	if DisplayServer.get_name() == "headless" or not is_steam_deck():
		return
	controls.pad_hud = ControlsSettings.HudMode.ALWAYS
	controls.gyro = true


static func _pad_names() -> Array:
	var names := []
	for device: int in Input.get_connected_joypads():
		names.append(Input.get_joy_name(device))
	return names


static func _dmi(file: String) -> String:
	if OS.get_name() != "Linux" or not FileAccess.file_exists(DMI_DIR + file):
		return ""
	return FileAccess.get_file_as_string(DMI_DIR + file)
