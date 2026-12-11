class_name BuildDock
extends Control
## Neon-Voxel build mode HUD matching neonpixel-hud.py:
## top color-coded status pills + utility buttons, central 2-panel BuildCatalog,
## and a full-width bottom bar with a raised Neon-Pink tool dock.

signal tool_selected(tool_id: StringName)
signal catalog_item_chosen(tool_id: StringName, item_key: String)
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

const CATALOG_TOOLS: Array = [
	[&"house", "Gebäude", ""],
	[&"district", "Viertel", ""],
	[&"green", "Grün & Deko", ""],
]
const CATALOG_IDS: Array[StringName] = [&"house", &"district", &"green"]

const DOCK_BTN := 16.0
const SMALL_BTN := 13.0

var tools: BuildToolList
var catalog: BuildCatalog
var _status: Label
var _active_lbl: Label
var _undo: Button
var _redo: Button
var _save: Button
var _tool_buttons := {}
var _dock_buttons := {}
var _current_tool: StringName = &"select"
var _sub: PanelContainer
var _sub_row: HBoxContainer
var _quick_strip: PanelContainer
var _quick_row: HBoxContainer
var _quick_key: String = ""
var _col: VBoxContainer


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
	_build_top_bar()
	_build_bottom_bar()
	_build_catalog()
	_build_tools()
	set_history(false, false)


func _build_catalog() -> void:
	catalog = BuildCatalog.new(CATALOG_TOOLS)
	catalog.tool_chosen.connect(_on_tool_pressed)
	catalog.item_chosen.connect(catalog_item_chosen.emit)
	add_child(catalog)


func _build_top_bar() -> void:
	var left := HBoxContainer.new()
	left.name = "TopLeft"
	left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	left.offset_left = 6.0
	left.offset_top = 4.0
	left.add_theme_constant_override("separation", 5)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	_build_city_pill(left)
	_build_tool_pill(left)
	var right := HBoxContainer.new()
	right.name = "Ecke"
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_top = 4.0
	right.offset_right = -36.0
	right.add_theme_constant_override("separation", 3)
	add_child(right)
	_util_btn(right, &"help", NeonPalette.NEON_CYAN, "Baukatalog öffnen", _toggle_catalog)
	_util_btn(right, &"map", NeonPalette.NEON_VIOLET, "Kartenmenü (M)", map_menu_pressed.emit)
	_util_btn(right, &"check", NeonPalette.NEON_PINK, "Spielbereit prüfen (P)", check_pressed.emit)
	_util_btn(right, &"preview", NeonPalette.NEON_YELLOW, "Vorschau (F5)", preview_pressed.emit)
	_util_btn(right, &"play", NeonPalette.NEON_GREEN, "Spielen (B)", play_pressed.emit)


func _build_city_pill(parent: HBoxContainer) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.ASPHALT, NeonPalette.NEON_PINK, 3.0)
	)
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	row.add_child(PixelIcon.new(&"skyline", NeonPalette.NEON_PINK, 10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var name_lbl := Label.new()
	name_lbl.text = "NIVO CITY"
	name_lbl.add_theme_font_size_override("font_size", 6)
	name_lbl.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	col.add_child(name_lbl)
	var bar := ColorRect.new()
	bar.color = NeonPalette.NEON_VIOLET
	bar.custom_minimum_size = Vector2(44.0, 2.0)
	col.add_child(bar)


func _build_tool_pill(parent: HBoxContainer) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.ASPHALT, NeonPalette.NEON_CYAN, 3.0)
	)
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	row.add_child(PixelIcon.new(&"hammer", NeonPalette.NEON_CYAN, 10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	_active_lbl = Label.new()
	_active_lbl.text = "AUSWÄHLEN"
	_active_lbl.add_theme_font_size_override("font_size", 5)
	_active_lbl.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	col.add_child(_active_lbl)
	var sub := Label.new()
	sub.text = "KARTENEDITOR"
	sub.add_theme_font_size_override("font_size", 4)
	sub.add_theme_color_override("font_color", NeonPalette.NEON_GREEN)
	col.add_child(sub)


func _util_btn(parent: Node, id: StringName, col: Color, tip: String, cb: Callable) -> void:
	var b := NeonHudStyle.pixel_btn(
		id, col, tip, 16.0, NeonPalette.SIDEWALK, NeonPalette.NEON_VIOLET, col
	)
	b.pressed.connect(cb)
	parent.add_child(b)


func _build_bottom_bar() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_col = col
	_sub = PanelContainer.new()
	_sub.name = "Unterwerkzeuge"
	_sub.visible = false
	_sub.theme = UiTheme.build(true)
	_sub.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_CYAN, 3.0)
	)
	_sub_row = HBoxContainer.new()
	_sub_row.add_theme_constant_override("separation", 2)
	_sub.add_child(_sub_row)
	_sub.custom_minimum_size.x = 360.0
	_sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_sub)
	_quick_strip = PanelContainer.new()
	_quick_strip.name = "QuickStrip"
	_quick_strip.visible = false
	_quick_strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_quick_strip.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_PINK, 3.0)
	)
	_quick_row = HBoxContainer.new()
	_quick_row.add_theme_constant_override("separation", 3)
	_quick_strip.add_child(_quick_row)
	col.add_child(_quick_strip)
	var strip := PanelContainer.new()
	strip.name = "Leiste"
	var ssb := NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_VIOLET, 2.0)
	ssb.border_width_left = 0
	ssb.border_width_right = 0
	ssb.border_width_bottom = 0
	strip.add_theme_stylebox_override("panel", ssb)
	col.add_child(strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	strip.add_child(row)
	_build_bottom_left(row)
	_build_center_dock(row)
	_build_bottom_right(row)


func _build_bottom_left(row: HBoxContainer) -> void:
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.SIDEWALK, NeonPalette.NEON_CYAN, 1.0)
	)
	row.add_child(cap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	cap.add_child(h)
	_undo = _small_btn(h, &"undo", NeonPalette.UI_TEXT, "Rückgängig (Strg+Z)", undo_pressed.emit)
	_redo = _small_btn(h, &"redo", NeonPalette.NEON_PINK, "Wiederholen (Strg+Y)", redo_pressed.emit)
	_save = _small_btn(h, &"save", NeonPalette.NEON_CYAN, "Speichern (Strg+S)", save_pressed.emit)
	var grid := _small_btn(row, &"grid", NeonPalette.NEON_CYAN, "Raster (G)", Callable())
	grid.toggle_mode = true
	grid.button_pressed = true
	grid.toggled.connect(func(on: bool) -> void: overlay_toggled.emit(on))
	_small_btn(row, &"areas", NeonPalette.NEON_YELLOW, "Viertel-Ansicht (V)", areas_toggled.emit)
	_small_btn(row, &"plan", NeonPalette.NEON_VIOLET, "2D-Plan (Tab)", plan_toggled.emit)


func _build_center_dock(row: HBoxContainer) -> void:
	var wrap := CenterContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(wrap)
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.ASPHALT, NeonPalette.NEON_PINK, 2.0)
	)
	wrap.add_child(dock)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	dock.add_child(h)
	var group := ButtonGroup.new()
	for t: Array in TOOLS:
		var id: StringName = t[0]
		var col: Color = NeonHudStyle.TOOL_COLORS.get(id, NeonPalette.NEON_CYAN)
		var b := NeonHudStyle.pixel_btn(
			id, col, str(t[1]), DOCK_BTN, NeonPalette.NIGHT_SKY, NeonPalette.SIDEWALK_JOINT, col
		)
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func() -> void: _on_dock_clicked(id))
		h.add_child(b)
		_dock_buttons[id] = b


func _build_bottom_right(row: HBoxContainer) -> void:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.ASPHALT, NeonPalette.NEON_CYAN, 2.0)
	)
	row.add_child(pill)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_override("font", UiFonts.mono())
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	_status.add_theme_font_size_override("font_size", 5)
	pill.add_child(_status)
	var cat_btn := NeonHudStyle.pixel_btn(
		&"chart",
		NeonPalette.NEON_PINK,
		"Baukatalog ein/aus",
		15.0,
		NeonPalette.SIDEWALK,
		NeonPalette.NEON_PINK,
		NeonPalette.NEON_CYAN
	)
	cat_btn.pressed.connect(_toggle_catalog)
	row.add_child(cat_btn)


func _small_btn(parent: Node, id: StringName, col: Color, tip: String, cb: Callable) -> Button:
	var b := NeonHudStyle.pixel_btn(
		id, col, tip, SMALL_BTN, NeonPalette.NIGHT_SKY, NeonPalette.CURB, NeonPalette.NEON_CYAN
	)
	if cb.is_valid():
		b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _toggle_catalog() -> void:
	if catalog.visible:
		catalog.hide_catalog()
	else:
		var cat_id := _current_tool if CATALOG_IDS.has(_current_tool) else &"house"
		catalog.open_for(cat_id)


func _on_dock_clicked(id: StringName) -> void:
	if CATALOG_IDS.has(id):
		if id == _current_tool and catalog.visible:
			catalog.hide_catalog()
		else:
			_on_tool_pressed(id)
			catalog.open_for(id)
	else:
		catalog.hide_catalog()
		_on_tool_pressed(id)


func _refresh_quick_strip(id: StringName) -> void:
	if _quick_strip == null:
		return
	for c: Node in _quick_row.get_children():
		c.queue_free()
	var entries: Array = []
	if id == &"street":
		for t: Array in RoadRules.TYPES:
			entries.append([str(t[0]), str(t[1]), CatalogThumbs.road(str(t[0]))])
	elif id == &"terrain":
		for i: int in TerrainBrush.NAMES.size():
			entries.append([str(i), TerrainBrush.NAMES[i], CatalogThumbs.terrain(i)])
	_quick_strip.visible = not entries.is_empty()
	if entries.is_empty():
		return
	if _quick_key.is_empty():
		_quick_key = str(entries[0][0])
	for e: Array in entries:
		var key := str(e[0])
		var active := key == _quick_key
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = str(e[1])
		b.custom_minimum_size = Vector2(36.0, 38.0)
		b.add_theme_stylebox_override(
			"normal",
			NeonHudStyle.panel(
				NeonPalette.SIDEWALK if active else NeonPalette.ASPHALT,
				NeonPalette.NEON_CYAN if active else NeonPalette.SIDEWALK_JOINT,
				2.0
			)
		)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.add_theme_constant_override("separation", 1)
		b.add_child(col)
		var tr := TextureRect.new()
		tr.texture = e[2] as Texture2D
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(tr)
		var l := Label.new()
		l.text = str(e[1]).get_slice(" ", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 4)
		l.add_theme_color_override(
			"font_color", NeonPalette.NEON_CYAN if active else NeonPalette.UI_TEXT_DIM
		)
		col.add_child(l)
		b.pressed.connect(
			func() -> void:
				_quick_key = key
				_refresh_quick_strip(id)
				catalog_item_chosen.emit(id, key)
		)
		_quick_row.add_child(b)


func _build_tools() -> void:
	tools = BuildToolList.new(TOOLS)
	tools.visible = false
	add_child(tools)
	_tool_buttons = tools.buttons
	tools.tool_pressed.connect(_on_tool_pressed)
	set_tool(&"select")


func _on_tool_pressed(id: StringName) -> void:
	set_tool(id)
	if id != &"house":
		tools.show_thumb(null)
	tool_selected.emit(id)


func set_status(text: String) -> void:
	_status.text = text


func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	var b := get_tool_button(id)
	if b != null:
		b.button_pressed = true
	if _dock_buttons.has(id):
		(_dock_buttons[id] as Button).button_pressed = true
	if _active_lbl != null:
		_active_lbl.text = tool_name(id).to_upper()
	_quick_key = ""
	_refresh_quick_strip(id)
	tools.show_help(id, tool_name(id))


func get_tool_button(id: StringName) -> Button:
	return _tool_buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


func set_dirty(dirty: bool) -> void:
	if _save == null:
		return
	_save.modulate = NeonPalette.NEON_PINK if dirty else Color.WHITE
	_save.tooltip_text = (
		"Karte speichern (Strg/Cmd+S) – ungespeicherte Änderungen"
		if dirty
		else "Karte speichern (Strg/Cmd+S) – alles gespeichert"
	)


func set_history(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


func add_extra(node: Control) -> void:
	if node is BudgetBar:
		node.visible = false
		add_child(node)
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
