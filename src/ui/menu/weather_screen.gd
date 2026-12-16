class_name WeatherScreen
extends MenuScreen
## Weather of the world (host and single player): season, how often bad weather
## comes, which situations may happen, and a manual situation now. Sends
## [WeatherMessage]; the server answers with the new state.

const HINT := "Enter übernehmen · Esc zurück"
const SEASON_NAMES := {
	"fruehling": "Frühling", "sommer": "Sommer", "herbst": "Herbst", "winter": "Winter"
}
const SITUATION_NAMES := {
	"klar": "Klar",
	"leicht_bewoelkt": "Leicht bewölkt",
	"bedeckt": "Bedeckt",
	"nebel": "Nebel",
	"niesel": "Niesel",
	"regen": "Regen",
	"sturm": "Sturm",
	"gewitter": "Gewitter",
	"schnee": "Schnee (nur Winter)",
	"schneesturm": "Schneesturm (nur Winter)",
}
const FREQUENCIES: Array[float] = [0.0, 0.5, 1.0, 2.0]
const FREQUENCY_NAMES: PackedStringArray = ["Nie", "Selten", "Normal", "Oft"]
## Manual duration in game hours; 0 = until revoked.
const DURATIONS: Array[float] = [1.0, 3.0, 6.0, 0.0]
const DURATION_NAMES: PackedStringArray = ["1 Stunde", "3 Stunden", "6 Stunden", "Bis auf Widerruf"]

var client: GameClient
var _season := OptionButton.new()
var _frequency := OptionButton.new()
var _allowed: Dictionary[String, CheckButton] = {}
var _manual := OptionButton.new()
var _duration := OptionButton.new()
var _manual_touched := false


func _init() -> void:
	super._init("WETTER", HINT, HINT)
	name = "WeatherScreen"
	limit_height(420.0)


func _ready() -> void:
	var now: Dictionary = client.state.weather
	_caption("Jahreszeit")
	for key: String in WeatherSettings.SEASONS:
		_season.add_item(SEASON_NAMES[key])
	_season.selected = WeatherSettings.SEASONS.find(str(now.get("jahreszeit", "winter")))
	list.add_child(_season)
	_caption("Schlechtes Wetter")
	for label: String in FREQUENCY_NAMES:
		_frequency.add_item(label)
	_frequency.selected = _nearest(float(now.get("haeufigkeit", 1.0)))
	list.add_child(_frequency)
	_caption("Mögliche Wetterlagen")
	var allowed: Array = now.get("erlaubt", [])
	for key: String in WeatherSettings.SITUATIONS:
		var check := CheckButton.new()
		check.text = SITUATION_NAMES[key]
		check.button_pressed = key in allowed
		list.add_child(check)
		_allowed[key] = check
	_add_manual(now)
	add_button("Übernehmen", _confirm)
	add_button("Zurück", closed.emit)
	_season.grab_focus()


func _add_manual(now: Dictionary) -> void:
	_caption("Wetter jetzt festlegen")
	_manual.add_item("Automatisch")
	for key: String in WeatherSettings.SITUATIONS:
		_manual.add_item(str(SITUATION_NAMES[key]).get_slice(" (", 0))
	var manual: Dictionary = now.get("manuell", {})
	_manual.selected = WeatherSettings.SITUATIONS.find(str(manual.get("lage", ""))) + 1
	_manual.item_selected.connect(func(_i: int) -> void: _manual_touched = true)
	list.add_child(_manual)
	for label: String in DURATION_NAMES:
		_duration.add_item(label)
	_duration.selected = DURATIONS.size() - 1
	_duration.item_selected.connect(func(_i: int) -> void: _manual_touched = true)
	list.add_child(_duration)


func _caption(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(label)


func _nearest(value: float) -> int:
	var best := 0
	for i: int in FREQUENCIES.size():
		if absf(FREQUENCIES[i] - value) < absf(FREQUENCIES[best] - value):
			best = i
	return best


## The settings and, if the manual choice was touched, the manual order.
func _confirm() -> void:
	var allowed: Array = []
	for key: String in _allowed:
		if _allowed[key].button_pressed:
			allowed.append(key)
	var settings := {
		"jahreszeit": WeatherSettings.SEASONS[maxi(_season.selected, 0)],
		"haeufigkeit": FREQUENCIES[maxi(_frequency.selected, 0)],
		"erlaubt": allowed,
	}
	var manual := {}
	if _manual_touched:
		var pick := _manual.selected - 1
		manual = {
			"lage": WeatherSettings.SITUATIONS[pick] if pick >= 0 else "",
			"stunden": DURATIONS[maxi(_duration.selected, 0)],
		}
	client.request(
		func(id: int, player: String) -> Dictionary:
			return WeatherMessage.change(id, player, settings, manual)
	)
	closed.emit()
