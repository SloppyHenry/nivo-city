class_name BuildDock
extends Control
## Build mode dock: tool list with help on the left (main menu style), narrow bar for
## undo, views and play at the bottom, sub-tools as a small row above it, logo, status
## and budget compact in the top right.

signal tool_selected(tool_id: StringName)
signal overlay_toggled(on: bool)
signal plan_toggled
signal areas_toggled
signal undo_pressed
signal redo_pressed
signal play_pressed
signal map_menu_pressed
signal check_pressed
signal save_pressed
signal preview_pressed

## (ID, label, from which step usable; "" = now).
const TOOLS: Array = [
	[&"select", "Auswählen", ""],
	[&"start", "Spielerstart", ""],
	[&"street", "Straßen bauen", ""],
	[&"district", "Viertel füllen", ""],
	[&"house", "Einzelnes Haus", ""],
	[&"green", "Grün und Deko", ""],
	[&"terrain", "Gelände", ""],
	[&"demolish", "Abreißen", ""],
]

const LOGO := "res://assets/logo/nivo_logo_660.png"

var tools: BuildToolList
var _status: Label
var _undo: IconButton
var _redo: IconButton
var _tool_buttons := {}
var _current_tool: StringName = &"select"
var _sub: PanelContainer
var _sub_row: HBoxContainer
var _save: IconButton
var _col: VBoxContainer
var _corner_row: HBoxContainer


## Wires all dock buttons at once (called by the build mode).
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
	# Centered in the space right of the tool list, so wide bars never run under it.
	col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	col.offset_left = BuildToolList.WIDTH + 12.0
	col.offset_right = -4.0
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_bottom = -3.0
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_col = col
	_sub = PanelContainer.new()
	_sub.name = "Unterwerkzeuge"
	_sub.visible = false
	_sub.theme = UiTheme.build(true)
	_sub.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.62), Color(NeonPalette.UI_ACCENT, 0.55), 1.0)
	)
	# Full width so the tool bars (flow containers) wrap into a second line
	# instead of running off the screen.
	_sub_row = HBoxContainer.new()
	_sub_row.add_theme_constant_override("separation", 3)
	_sub.add_child(_sub_row)
	_sub.size_flags_horizontal = Control.SIZE_FILL
	col.add_child(_sub)
	var bar := PanelContainer.new()
	bar.name = "Leiste"
	bar.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.62), Color(NeonPalette.UI_ACCENT, 0.55), 2.0)
	)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	bar.add_child(row)
	_build_tools()
	_undo = _icon(row, &"undo", "Rückgängig (Strg+Z)", undo_pressed.emit)
	_redo = _icon(row, &"redo", "Wiederholen (Strg+Y)", redo_pressed.emit)
	_save = _icon(row, &"save", "Karte speichern (Strg/Cmd+S)", save_pressed.emit)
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
	_icon(row, &"preview", "Vorschau der Stadt (F5)", preview_pressed.emit)
	_icon(row, &"play", "Zum Spielen wechseln (B)", play_pressed.emit)
	set_history(false, false)


## Status line and budget compact in the top right.
func _build_corner() -> void:
	var corner := PanelContainer.new()
	corner.name = "Ecke"
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_top = 3.0
	corner.offset_right = -40.0  # left of the FPS display
	corner.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.5), Color(NeonPalette.AMBIENT, 0.8), 2.0)
	)
	add_child(corner)
	_corner_row = HBoxContainer.new()
	_corner_row.add_theme_constant_override("separation", 6)
	corner.add_child(_corner_row)
	var logo := TextureRect.new()
	logo.texture = load(LOGO) as Texture2D
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(36.0, 14.0)
	_corner_row.add_child(logo)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_override("font", UiFonts.mono())
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_status.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL - 1)
	_corner_row.add_child(_status)


func _build_tools() -> void:
	tools = BuildToolList.new(TOOLS)
	add_child(tools)
	_tool_buttons = tools.buttons
	tools.tool_pressed.connect(_on_tool_pressed)
	tools.collapsed_changed.connect(
		func(w: float) -> void: _col.offset_left = w + 12.0
	)
	_current_tool = &"select"
	(_tool_buttons[&"select"] as Button).button_pressed = true
	tools.show_help(&"select", tool_name(&"select"))


func _on_tool_pressed(id: StringName) -> void:
	_current_tool = id
	tools.show_help(id, tool_name(id))
	if id != &"house":
		tools.show_thumb(null)
	tool_selected.emit(id)


func _icon(parent: Node, id: StringName, tip: String, cb: Callable) -> IconButton:
	var b := IconButton.new(id, tip)
	if cb.is_valid():
		b.pressed.connect(cb)
	parent.add_child(b)
	return b


func set_status(text: String) -> void:
	_status.text = text


## Clamped tool ID and label for the gamepad cycle.
func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	var b := get_tool_button(id)
	if b != null:
		b.button_pressed = true
	tools.show_help(id, tool_name(id))


func get_tool_button(id: StringName) -> Button:
	return _tool_buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


## Enables or grays out undo/redo.
## Marks the save button while there are unsaved changes.
func set_dirty(dirty: bool) -> void:
	if _save == null:
		return
	_save.modulate = NeonPalette.UI_ACCENT.lightened(0.3) if dirty else Color.WHITE
	_save.tooltip_text = (
		"Karte speichern (Strg/Cmd+S) – ungespeicherte Änderungen"
		if dirty
		else "Karte speichern (Strg/Cmd+S) – alles gespeichert"
	)


func set_history(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


## Attaches an extra bar: the budget into the corner, toolbars into the small
## row above the bar (it only shows while one of them is visible).
func add_extra(node: Control) -> void:
	if node is BudgetBar:
		_corner_row.add_child(node)
		return
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if node is FlowContainer:
		(node as FlowContainer).alignment = FlowContainer.ALIGNMENT_CENTER
		node.add_theme_constant_override("v_separation", 2)
	_sub_row.add_child(node)


func _process(_delta: float) -> void:
	var any := false
	for c: Node in _sub_row.get_children():
		if c is Control and (c as Control).visible:
			any = true
			break
	if _sub.visible != any:
		_sub.visible = any
