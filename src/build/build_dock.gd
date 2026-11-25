class_name BuildDock
extends Control
## Dock des Bau-Modus: schmale Symbolleiste unten, Unterwerkzeuge als kleine Zeile darüber,
## Status und Budget kompakt oben rechts.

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
var _undo: IconButton
var _redo: IconButton
var _tool_buttons := {}
var _current_tool: StringName = &"select"
var _sub: PanelContainer
var _sub_row: HBoxContainer
var _corner_row: HBoxContainer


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
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_corner()
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_bottom = -3.0
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_sub = PanelContainer.new()
	_sub.name = "Unterwerkzeuge"
	_sub.visible = false
	_sub.theme = UiTheme.build(true)
	_sub.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.62), Color(NeonPalette.UI_ACCENT, 0.55), 1.0)
	)
	_sub_row = HBoxContainer.new()
	_sub_row.add_theme_constant_override("separation", 3)
	_sub.add_child(_sub_row)
	col.add_child(_sub)
	var bar := PanelContainer.new()
	bar.name = "Leiste"
	bar.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.62), Color(NeonPalette.UI_ACCENT, 0.55), 2.0)
	)
	col.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	bar.add_child(row)
	_build_tools(row)
	row.add_child(VSeparator.new())
	_undo = _icon(row, &"undo", "Rückgängig (Strg+Z)", undo_pressed.emit)
	_redo = _icon(row, &"redo", "Wiederholen (Strg+Y)", redo_pressed.emit)
	row.add_child(VSeparator.new())
	var grid := _icon(row, &"grid", "Boden-Überlagerung ein/aus (G)", Callable())
	grid.toggle_mode = true
	grid.button_pressed = true
	grid.toggled.connect(func(on: bool) -> void: overlay_toggled.emit(on))
	_icon(row, &"areas", "Info-Ansicht Viertel (V)", areas_toggled.emit)
	_icon(row, &"plan", "2D-Plan (Tab)", plan_toggled.emit)
	_icon(row, &"map", "Kartenmenü (M)", map_menu_pressed.emit)
	_icon(row, &"check", "Spielbereit prüfen (P)", check_pressed.emit)
	row.add_child(VSeparator.new())
	_icon(row, &"play", "Zum Spielen wechseln (B)", play_pressed.emit)
	set_history(false, false)


## Statuszeile und Budget kompakt oben rechts.
func _build_corner() -> void:
	var corner := PanelContainer.new()
	corner.name = "Ecke"
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_top = 3.0
	corner.offset_right = -40.0  # links neben der FPS-Anzeige
	corner.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.5), Color(NeonPalette.AMBIENT, 0.8), 2.0)
	)
	add_child(corner)
	_corner_row = HBoxContainer.new()
	_corner_row.add_theme_constant_override("separation", 6)
	corner.add_child(_corner_row)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_override("font", UiFonts.mono())
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_status.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL - 1)
	_corner_row.add_child(_status)


func _build_tools(row: HBoxContainer) -> void:
	var group := ButtonGroup.new()
	for t: Array in TOOLS:
		var id: StringName = t[0]
		var b := _icon(row, id, str(t[1]), Callable())
		b.toggle_mode = true
		b.button_group = group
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


func _icon(parent: Node, id: StringName, tip: String, cb: Callable) -> IconButton:
	var b := IconButton.new(id, tip)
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


## Zusätzliche Leiste einhängen: das Budget in die Ecke, Werkzeugleisten in die kleine
## Zeile über der Leiste (sie erscheint nur, solange eine davon sichtbar ist).
func add_extra(node: Control) -> void:
	if node is BudgetBar:
		_corner_row.add_child(node)
		return
	_sub_row.add_child(node)


func _process(_delta: float) -> void:
	var any := false
	for c: Node in _sub_row.get_children():
		if c is Control and (c as Control).visible:
			any = true
			break
	if _sub.visible != any:
		_sub.visible = any
