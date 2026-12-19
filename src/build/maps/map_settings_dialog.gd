class_name MapSettingsDialog
extends PanelContainer
## "Karteneinstellungen …": time of day, clock speed, weather and season the map starts with
## ([MapEnvironment]) and how the world ends at the border ([MapEdge]). Every value is a row
## "◀ value ▶" of buttons, so mouse, D-pad and A work alike (no option lists, no hover).
## "Übernehmen" reports both through [signal applied]; [BuildEdge] writes them into the map.

signal applied(environment: Dictionary, edge: Dictionary)
signal closed

const FONT_SIZE := 8
const VALUE_WIDTH := 92.0

## Current values: the keys of [method MapEnvironment.defaults] plus `rand`.
var values: Dictionary = {}

var _rows: Dictionary = {}
var _hint: Label


func _ready() -> void:
	name = "KarteneinstellungenDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := MapDialogStyle.frame(self, &"globe", "Karteneinstellungen")
	for row: Array in rows():
		_add_row(box, str(row[0]), str(row[1]))
	_hint = _label(box, "Hinweis", "")
	_hint.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	var buttons := HBoxContainer.new()
	buttons.name = "BtnZeile"
	box.add_child(buttons)
	_button(buttons, "BtnUebernehmen", "Übernehmen", _on_apply)
	_button(buttons, "BtnSchliessen", "Abbrechen", close)


## Rows: [key, label, values, display names].
static func rows() -> Array:
	var hours: Array = []
	var hour_names: Array = []
	for h: int in MapEnvironment.NIGHT_HOURS:
		hours.append(float(h))
		hour_names.append("%02d:00 Uhr" % h)
	var weather: Array = [MapEnvironment.AUTO]
	weather.append_array(Array(WeatherSettings.SITUATIONS))
	var weather_names: Array = ["Wechselnd"]
	for s: String in WeatherSettings.SITUATIONS:
		weather_names.append(WeatherScreen.SITUATION_NAMES[s])
	var seasons := Array(WeatherSettings.SEASONS)
	var season_names: Array = seasons.map(
		func(s: String) -> String: return WeatherScreen.SEASON_NAMES[s]
	)
	return [
		["uhrzeit", "Startzeit", hours, hour_names],
		["tempo", "Uhr", Array(MapEnvironment.SPEEDS), Array(MapEnvironment.SPEED_NAMES)],
		["wetter", "Wetter", weather, weather_names],
		["jahreszeit", "Jahreszeit", seasons, season_names],
		["rand", "Kartenrand", Array(MapEdge.KINDS), Array(MapEdge.KIND_NAMES)],
	]


## Shows the values of [param environment] and [param edge] (raw map data).
func open(environment: Dictionary, edge: Dictionary = {}) -> void:
	values = MapEnvironment.sanitize(environment)
	values["rand"] = MapEdge.kind(edge)
	_refresh()
	show()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	BuildPad.focus_first.call_deferred(self)


func close() -> void:
	visible = false
	closed.emit()


## Moves value [param key] by [param step] entries (wraps around).
func step(key: String, by: int) -> void:
	for row: Array in rows():
		if row[0] != key:
			continue
		var list: Array = row[2]
		var at := maxi(list.find(values.get(key)), 0)
		values[key] = list[(at + by + list.size()) % list.size()]
		var e := MapEnvironment.sanitize(values)
		values["wetter"] = e["wetter"]  # snow only in winter
	_refresh()


## The environment part of [member values] as map data.
func environment() -> Dictionary:
	var out := values.duplicate()
	out.erase("rand")
	return MapEnvironment.sanitize(out)


## The border part of [member values] as map data ({} = as before).
func edge() -> Dictionary:
	return MapEdge.stored({"art": values.get("rand", "")})


func _on_apply() -> void:
	visible = false
	applied.emit(environment(), edge())
	closed.emit()


func _refresh() -> void:
	for row: Array in rows():
		var shown := _rows.get(row[0]) as Label
		if shown == null:
			continue
		var list: Array = row[2]
		var at := list.find(values.get(row[0]))
		shown.text = str(row[3][at]) if at >= 0 else "?"
	if _hint == null:
		return
	var stands := float(values.get("tempo", 1.0)) == 0.0
	_hint.text = (
		"Die Uhr bleibt stehen, das Wetter wechselt weiter."
		if stands
		else "Nur Nachtstunden: Nivo City ist immer Nacht."
	)
	if not str(values.get("rand", "")).is_empty():
		_hint.text += (
			"\nDer Rand formt einen %d-m-Streifen; Rückgängig stellt ihn wieder her."
			% MapEdge.WIDTH
		)


func _add_row(box: VBoxContainer, key: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.name = "Zeile_" + key
	box.add_child(row)
	var l := _label(row, "Name", text)
	l.custom_minimum_size.x = 56.0
	_button(row, "Zurueck_" + key, "◀", step.bind(key, -1)).focus_mode = Control.FOCUS_ALL
	var shown := _label(row, "Wert_" + key, "")
	shown.custom_minimum_size.x = VALUE_WIDTH
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rows[key] = shown
	_button(row, "Weiter_" + key, "▶", step.bind(key, 1)).focus_mode = Control.FOCUS_ALL


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	MapDialogStyle.button(b, node_name == "BtnUebernehmen")
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## D-pad, A and B while open: exactly one focus step or press ([MapDialogPad]).
func _input(event: InputEvent) -> void:
	if MapDialogPad.handle(self, event, close):
		get_viewport().set_input_as_handled()
