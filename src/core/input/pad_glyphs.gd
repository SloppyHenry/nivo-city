class_name PadGlyphs
extends RefCounted
## Button names for the prompts. Every pad prompt is written once in Xbox terms ("A", "LB",
## "View") for the default layout and translated in one pass to the button that does the job
## now ([PadBinds]) in the names of the family in use (docs/concepts/CONTROLLER.md).
## The UI fonts have no PlayStation symbols, so those names are written out.

const NAMES := {
	PadDevice.Family.PLAYSTATION:
	{
		"A": "Kreuz",
		"B": "Kreis",
		"X": "Quadrat",
		"Y": "Dreieck",
		"LB": "L1",
		"RB": "R1",
		"LT": "L2",
		"RT": "R2",
		"View": "Create",
		"Start": "Options",
	},
	PadDevice.Family.NINTENDO:
	{
		"A": "B",
		"B": "A",
		"X": "Y",
		"Y": "X",
		"LB": "L",
		"RB": "R",
		"LT": "ZL",
		"RT": "ZR",
		"View": "-",
		"Start": "+",
	},
	PadDevice.Family.DECK: {"LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2"},
}
## D-pad arrows for the digits 1–4 in window lists (left, up, right, down).
const DIGIT_ARROWS: PackedStringArray = ["←", "↑", "→", "↓"]

static var _token: RegEx = null
static var _digit: RegEx = null


## [param text] with the Xbox button names replaced by those of the buttons doing their job,
## named as in [param family].
static func translate(text: String, family: PadDevice.Family) -> String:
	if not NAMES.has(family) and PadBinds.current.is_empty():
		return text
	if _token == null:
		_token = RegEx.create_from_string(
			"(?<![\\w-])(LB|RB|LT|RT|L3|R3|View|Start|A|B|X|Y|←|↑|→|↓)(?![\\w-])"
		)
	var out := ""
	var at := 0
	for m: RegExMatch in _token.search_all(text):
		var shown := family_name(PadBinds.shown_name(m.get_string()), family)
		out += text.substr(at, m.get_start() - at) + shown
		at = m.get_end()
	return out + text.substr(at)


## Name of Xbox button [param xbox] in [param family], without the layout ("A" -> "Kreuz").
static func family_name(xbox: String, family: PadDevice.Family) -> String:
	var names: Dictionary = NAMES.get(family, {})
	return str(names.get(xbox, xbox))


## Window text for the pad: key tokens ("[Enter]") become pad buttons from [param keys]
## ({"[Enter]": "A"}), and with [param digits] the list numbers 1–4 at a line start or after
## two spaces become D-pad arrows.
static func card_text(
	text: String, family: PadDevice.Family, keys: Dictionary, digits: bool
) -> String:
	var out := text
	for token: String in keys:
		out = out.replace(token, translate(str(keys[token]), family))
	if digits:
		out = _digits_to_arrows(out, family)
	return out


static func _digits_to_arrows(text: String, family: PadDevice.Family) -> String:
	if _digit == null:
		_digit = RegEx.create_from_string("(?m)(^|  )([1-4]) ")
	var out := ""
	var at := 0
	for m: RegExMatch in _digit.search_all(text):
		var arrow := family_name(
			PadBinds.shown_name(DIGIT_ARROWS[int(m.get_string(2)) - 1]), family
		)
		out += text.substr(at, m.get_start() - at) + m.get_string(1) + arrow + " "
		at = m.get_end()
	return out + text.substr(at)
