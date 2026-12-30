class_name MapNewDialog
extends PanelContainer
## "Neue Karte" dialog: name, size, template and seed, each with a label and a short help
## line, plus a picture of the map those choices make ([MapNewPreview], drawn in a worker
## thread). Size and template are "◀ value ▶" rows, so mouse, D-pad and A work alike.
## Reports the choice upward through [signal created]; the session creates the map.

signal created(kind: StringName, size_km: int, seed: int, display_name: String)
signal closed

const FONT_SIZE := 8
const LABEL_WIDTH := 52.0
const VALUE_WIDTH := 120.0

## [id, name, help]. Order = order of the row.
const KINDS: Array = [
	[MapTemplates.KIND_EMPTY, "Leer", "Flaches Land ohne Straßen. Du baust alles selbst."],
	[MapTemplates.KIND_CROSS, "Hauptachsen", "Zwei Hauptstraßen kreuzen sich in der Mitte."],
	[
		MapTemplates.KIND_NEONTAL,
		"Nivo heute",
		"Kopie der mitgelieferten Stadt Nivo. Die Größe gilt hier nicht."
	],
	[MapTemplates.KIND_GENERATED, "Gelände", "Hügel, Berge und Täler aus dem Seed, ohne Straßen."],
]
## [km, name]: the size of [constant MapTemplates.SIZES] in words.
const SIZES: Array = [
	[1, "Klein · 1,1 × 1,1 km"],
	[2, "Mittel · 2,1 × 2,1 km"],
	[3, "Groß · 2,9 × 1,9 km"],
	[5, "Riesig · 5 × 5 km"],
]
const SEED_HELP := "Zufallszahl für Hügel und Täler: gleicher Seed, gleiche Landschaft."

## Chosen row indices into [constant KINDS] and [constant SIZES].
var kind_index := 0
var size_index := 0

var _name: LineEdit
var _seed: SpinBox
var _values: Dictionary = {}
var _help: Label
var _error: Label
var _create: Button
var _preview := MapNewPreviewView.new()


func _ready() -> void:
	theme = UiTheme.build()
	name = "NeuDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := MapDialogStyle.frame(self, &"map", "Neue Karte")
	var main := HBoxContainer.new()
	main.add_theme_constant_override(&"separation", 10)
	box.add_child(main)
	var form := VBoxContainer.new()
	form.name = "Formular"
	form.add_theme_constant_override(&"separation", 4)
	main.add_child(form)
	_build_form(form)
	main.add_child(_preview)
	_preview.wanted = _choice
	_error = _label(box, "Fehler", "")
	_error.add_theme_color_override(&"font_color", NeonPalette.SIGNAL_RED)
	_two_lines(_error)
	_error.visible = false
	var buttons := HBoxContainer.new()
	buttons.name = "BtnZeile"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	_button(buttons, "BtnAbbrechen", "Abbrechen", close)
	_create = _button(buttons, "BtnErstellen", "Erstellen", _on_create)
	_refresh()


func _build_form(form: VBoxContainer) -> void:
	var name_row := _row(form, "Name")
	_name = LineEdit.new()
	_name.name = "FeldName"
	_name.placeholder_text = "Kartenname"
	_name.max_length = 60
	_name.custom_minimum_size.x = VALUE_WIDTH + 40.0
	_name.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_name.text_changed.connect(func(_t: String) -> void: _refresh())
	_name.text_submitted.connect(func(_t: String) -> void: _on_create())
	name_row.add_child(_name)
	_step_row(form, "groesse", "Größe")
	_step_row(form, "vorlage", "Vorlage")
	_help = _label(form, "HilfeVorlage", "")
	_dim(_help)
	var seed_row := _row(form, "Seed")
	_seed = SpinBox.new()
	_seed.name = "FeldSeed"
	_seed.max_value = 999999.0
	_seed.custom_minimum_size.x = VALUE_WIDTH - 28.0
	_seed.value_changed.connect(func(_v: float) -> void: _refresh())
	seed_row.add_child(_seed)
	_button(seed_row, "BtnWuerfeln", "Würfeln", roll)
	_dim(_label(form, "HilfeSeed", SEED_HELP))


func _row(parent: Node, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Zeile_" + text
	row.add_theme_constant_override(&"separation", 4)
	parent.add_child(row)
	_label(row, "Name", text).custom_minimum_size.x = LABEL_WIDTH
	return row


func _step_row(parent: Node, key: String, text: String) -> void:
	var row := _row(parent, text)
	_button(row, "Zurueck_" + key, "◀", step.bind(key, -1))
	var shown := _label(row, "Wert_" + key, "")
	shown.custom_minimum_size.x = VALUE_WIDTH
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_values[key] = shown
	_button(row, "Weiter_" + key, "▶", step.bind(key, 1))


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _dim(l: Label) -> void:
	l.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	_two_lines(l)


## Wrapped text in a fixed box of two lines. A plain wrapping label asks for the height it
## would need at width 0 first; the menu would grow far beyond the screen and stay there.
func _two_lines(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	l.custom_minimum_size = Vector2(LABEL_WIDTH + VALUE_WIDTH + 40.0, 3.0 * FONT_SIZE + 4.0)


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	MapDialogStyle.button(b, node_name == "BtnErstellen")
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## Opens the dialog with an empty name (the placeholder says what belongs there).
func open() -> void:
	_name.text = ""
	_error.visible = false
	visible = true
	_refresh()
	if is_inside_tree():
		_name.grab_focus.call_deferred()


func close() -> void:
	visible = false
	closed.emit()


## Moves row [param key] ("groesse" or "vorlage") by [param by] entries (wraps around).
func step(key: String, by: int) -> void:
	if key == "groesse":
		size_index = posmod(size_index + by, SIZES.size())
	else:
		kind_index = posmod(kind_index + by, KINDS.size())
	_refresh()


## A new random seed.
func roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_seed.value = float(rng.randi_range(0, 999999))


## Shows [param text] below the form (the map could not be made); the dialog stays open.
func show_error(text: String) -> void:
	_error.text = text
	_error.visible = not text.is_empty()


## Current choice: {kind, size_km, seed}.
func _choice() -> Dictionary:
	return {
		"kind": KINDS[kind_index][0] as StringName,
		"size_km": int(SIZES[size_index][0]),
		"seed": int(_seed.value),
	}


func _refresh() -> void:
	(_values["groesse"] as Label).text = str(SIZES[size_index][1])
	(_values["vorlage"] as Label).text = str(KINDS[kind_index][1])
	_help.text = str(KINDS[kind_index][2])
	_create.disabled = _name.text.strip_edges().is_empty()
	if visible:
		_preview.request()


func _on_create() -> void:
	var label := _name.text.strip_edges()
	if label.is_empty():
		_name.grab_focus()
		return
	var c := _choice()
	show_error("")
	created.emit(c["kind"] as StringName, int(c["size_km"]), int(c["seed"]), label)


## D-pad, A and B while open: exactly one focus step or press ([MapDialogPad]).
func _input(event: InputEvent) -> void:
	if MapDialogPad.handle(self, event, close):
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
