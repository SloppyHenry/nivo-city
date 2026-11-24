class_name BuildDock
extends Control
## Dock des Bau-Modus: Werkzeug-Leiste unten, Statuszeile darüber (Draw Calls, fps, Höhe).
## „Gelände“ kommt mit B5.

signal tool_selected(tool_id: StringName)
signal overlay_toggled(on: bool)
signal plan_toggled
signal areas_toggled
signal undo_pressed
signal redo_pressed
signal play_pressed
signal map_menu_pressed
signal check_pressed

## (Kennung, Beschriftung, ab welchem Schritt nutzbar; "" = jetzt).
const TOOLS: Array = [
	[&"select", "Auswählen", ""],
	[&"start", "Start", ""],
	[&"street", "Straße", ""],
	[&"district", "Viertel", ""],
	[&"house", "Haus", ""],
	[&"green", "Grün", ""],
	[&"terrain", "Gelände", ""],
	[&"demolish", "Abriss", ""],
]

var _status: Label
var _undo: Button
var _redo: Button
var _tool_buttons := {}
var _current_tool: StringName = &"select"
var _col: VBoxContainer


## Alle Dock-Knöpfe auf einmal verdrahten (vom Bau-Modus aufgerufen).
func connect_all(callbacks: Array) -> void:
	var signals := [
		play_pressed,
		undo_pressed,
		redo_pressed,
		plan_toggled,
		areas_toggled,
		overlay_toggled,
		tool_selected,
		map_menu_pressed,
		check_pressed
	]
	for i: int in mini(callbacks.size(), signals.size()):
		signals[i].connect(callbacks[i])


func _ready() -> void:
	theme = NeonThemeBuilder.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	var col := VBoxContainer.new()
	_col = col
	bar.add_child(col)
	_status = Label.new()
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_status.add_theme_font_size_override("font_size", 8)
	col.add_child(_status)
	var row := HFlowContainer.new()
	col.add_child(row)
	_build_tools(row)
	row.add_child(VSeparator.new())
	_undo = _button(row, "↶", "Rückgängig (Strg+Z)", undo_pressed.emit)
	_redo = _button(row, "↷", "Wiederholen (Strg+Y)", redo_pressed.emit)
	row.add_child(VSeparator.new())
	var grid := _button(row, "Raster", "Boden-Überlagerung ein/aus (G)", Callable())
	grid.toggle_mode = true
	grid.button_pressed = true
	grid.toggled.connect(func(on: bool) -> void: overlay_toggled.emit(on))
	_button(row, "Viertel", "Info-Ansicht Viertel (V)", areas_toggled.emit)
	_button(row, "Plan", "2D-Plan (Tab)", plan_toggled.emit)
	_button(row, "Karte", "Kartenmenü (M)", map_menu_pressed.emit)
	_button(row, "Prüfen", "Spielbereit prüfen (P)", check_pressed.emit)
	_button(row, "▶ Spielen", "Zum Spielen wechseln (B)", play_pressed.emit)
	set_history(false, false)


func _build_tools(row: HFlowContainer) -> void:
	var group := ButtonGroup.new()
	for t: Array in TOOLS:
		var b := _button(row, str(t[1]), "", Callable())
		b.toggle_mode = true
		b.button_group = group
		var id: StringName = t[0]
		if str(t[2]) != "":
			b.disabled = true
			b.tooltip_text = "kommt mit %s" % t[2]
		b.pressed.connect(_on_tool_pressed.bind(id))
		_tool_buttons[id] = b
	_current_tool = &"select"
	(_tool_buttons[&"select"] as Button).button_pressed = true


func _on_tool_pressed(id: StringName) -> void:
	_current_tool = id
	tool_selected.emit(id)


func _button(parent: Node, label: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 16)
	if cb.is_valid():
		b.pressed.connect(cb)
	parent.add_child(b)
	return b


func set_status(text: String) -> void:
	_status.text = text


## B6-D: Geklemmte Werkzeugkennung und Beschriftung für den Pad-Zyklus.
func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	var b := get_tool_button(id)
	if b != null:
		b.button_pressed = true


func get_tool_button(id: StringName) -> Button:
	return _tool_buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


## Rückgängig/Wiederholen ein- oder ausgrauen.
func set_history(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


## Zusätzliche Leiste (z. B. Straßen) über der Werkzeugzeile einhängen.
func add_extra(node: Control) -> void:
	_col.add_child(node)
	_col.move_child(node, 1)
