class_name BuildDock
extends Control
## Map editor HUD in the violet glass look of the main menu: top bar with file
## and history buttons, tool tiles and map card on the left, properties of the
## current tool on the right, catalog with category pills and search below,
## status bar with view buttons and "Spiel starten". Layout: [BuildDockFrame].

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
signal camera_turn_pressed(delta_deg: float)
signal camera_zoom_pressed(delta_h: float)

## (ID, label, from which step usable; "" = now). Kept public for [PadMath].
const TOOLS: Array = [
	[&"select", "Auswählen", ""],
	[&"start", "Spielerstart", ""],
	[&"stop", "Haltepunkte", ""],
	[&"street", "Straßen bauen", ""],
	[&"district", "Viertel füllen", ""],
	[&"house", "Einzelnes Haus", ""],
	[&"green", "Grün und Deko", ""],
	[&"terrain", "Gelände", ""],
	[&"water", "Gewässer", ""],
	[&"demolish", "Abreißen", ""],
]
const CATALOG_TOOLS: Array = [
	[&"house", "Gebäude", ""],
	[&"district", "Viertel", ""],
	[&"green", "Grün & Deko", ""],
]
const CARD_LIMIT := 60

var tools: BuildToolList
var catalog: BuildCatalog
var _tool_buttons := {}
var _current_tool: StringName = &"select"
var _tab: StringName = &""
var _query := ""
var _active_key := ""
var _items_cache: Dictionary = {}
var _grid_on := true
var _dirty := false
var _top: Dictionary
var _props: Dictionary
var _cat: Dictionary
var _bar: Dictionary
var _tiles: GridContainer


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
		check_pressed,
	]
	for i: int in mini(callbacks.size(), signals.size()):
		signals[i].connect(callbacks[i])


func _ready() -> void:
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = (
		BuildDockFrame
		. top_bar(
			self,
			{
				"map": map_menu_pressed.emit,
				"save": save_pressed.emit,
				"undo": undo_pressed.emit,
				"redo": redo_pressed.emit,
				"check": check_pressed.emit,
			}
		)
	)
	_tiles = BuildDockFrame.tool_panel(self)
	_props = BuildDockFrame.properties(self, func() -> void: _props["panel"].visible = false)
	_cat = BuildDockFrame.catalog(self, _on_search)
	_bar = BuildDockFrame.status_bar(self, play_pressed.emit, preview_pressed.emit)
	_build_compat_nodes()
	_rebuild_view_btns()
	set_history(false, false)
	_sync_detail()


func _process(_d: float) -> void:
	if Engine.get_process_frames() % 30 == 0:
		(_top["fps"] as Label).text = "%d FPS" % roundi(Engine.get_frames_per_second())


func _build_compat_nodes() -> void:
	catalog = BuildCatalog.new(CATALOG_TOOLS)
	catalog.tool_chosen.connect(_on_tool_pressed)
	catalog.item_chosen.connect(catalog_item_chosen.emit)
	add_child(catalog)
	tools = BuildToolList.new(TOOLS)
	tools.visible = false
	add_child(tools)
	_tool_buttons = tools.buttons
	tools.tool_pressed.connect(_on_tool_pressed)
	set_tool(&"select")


func _rebuild_tiles() -> void:
	for c: Node in _tiles.get_children():
		c.queue_free()
	for s: Array in BuildDockItems.SIDEBAR_SPECS:
		var tid: StringName = s[0]
		_tiles.add_child(
			BuildDockLayout.tool_tile(
				s[1] as StringName, str(s[2]), _current_tool == tid, _on_tool_pressed.bind(tid)
			)
		)


func _rebuild_view_btns() -> void:
	var row := _bar["views"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	var sq := BuildDockLayout.square
	row.add_child(sq.call(&"grid_all", "Raster an/aus (G)", _grid_on, _toggle_grid))
	row.add_child(
		sq.call(&"rotate", "Kamera 45° drehen (Q/E)", false, camera_turn_pressed.emit.bind(45.0))
	)
	row.add_child(sq.call(&"layers", "Viertel-Ansicht (V)", false, areas_toggled.emit))
	row.add_child(sq.call(&"map", "2D-Stadtplan (Tab)", false, plan_toggled.emit))


func _toggle_grid() -> void:
	_grid_on = not _grid_on
	overlay_toggled.emit(_grid_on)
	_rebuild_view_btns()


func _sync_detail() -> void:
	if _props.is_empty():
		return
	for s: Array in BuildDockItems.SIDEBAR_SPECS:
		if s[0] == _current_tool:
			(_props["title"] as Label).text = tool_name(_current_tool)
			(_props["desc"] as Label).text = str(s[3])
			break
	(_props["thumb"] as TextureRect).texture = BuildDockItems.thumb(
		_current_tool, _items_for(_current_tool)
	)
	_props["panel"].visible = true
	_render_catalog()


## Category pills with counts, then the cards of the tab (filtered by the search).
func _render_catalog() -> void:
	var tabs := _cat["tabs"] as HBoxContainer
	for c: Node in tabs.get_children():
		c.queue_free()
	for t: Array in BuildDockItems.CATALOG_TABS:
		var tid: StringName = t[0]
		var label := "%s (%d)" % [str(t[2]), _items_of_tab(tid).size()]
		tabs.add_child(
			BuildDockLayout.pill(t[1] as StringName, label, _tab == tid, _on_tab.bind(tid))
		)
	var row := _cat["cards"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	var shown := 0
	for it: Dictionary in _items_of_tab(_tab):
		if shown >= CARD_LIMIT:
			break
		var title := str(it["name"])
		if not _query.is_empty() and title.to_lower().find(_query) < 0:
			continue
		var key := str(it["key"])
		var tool_id: StringName = it["tool"]
		row.add_child(
			BuildDockLayout.item_card(
				title, BuildDockItems.tex(it), _active_key == key, _on_card.bind(tool_id, key)
			)
		)
		shown += 1


func _items_of_tab(tid: StringName) -> Array:
	if tid != &"":
		return _items_for(tid)
	var out: Array = []
	for t: Array in BuildDockItems.CATALOG_TABS:
		if t[0] != &"":
			out.append_array(_items_for(t[0] as StringName))
	return out


func _on_tab(tid: StringName) -> void:
	_tab = tid
	_render_catalog()


func _on_search(text: String) -> void:
	_query = text.strip_edges().to_lower()
	_render_catalog()


func _on_card(tool_id: StringName, key: String) -> void:
	_active_key = key
	if _current_tool != tool_id:
		_on_tool_pressed(tool_id)
	catalog_item_chosen.emit(tool_id, key)
	_render_catalog()


func _items_for(cid: StringName) -> Array:
	if not _items_cache.has(cid):
		_items_cache[cid] = BuildDockItems.items_for(cid)
	return _items_cache[cid] as Array


func _on_tool_pressed(id: StringName) -> void:
	set_tool(id)
	if id != &"house":
		tools.show_thumb(null)
	tool_selected.emit(id)


func set_status(text: String) -> void:
	if not _bar.is_empty():
		(_bar["status"] as Label).text = text


func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	if id in [&"house", &"district", &"street", &"green"]:
		_tab = id
	var b := get_tool_button(id)
	if b != null:
		b.button_pressed = true
	_rebuild_tiles()
	_sync_detail()
	tools.show_help(id, tool_name(id))


func get_tool_button(id: StringName) -> Button:
	return _tool_buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


func set_dirty(dirty: bool) -> void:
	_dirty = dirty
	if not _top.is_empty():
		(_top["save"] as Button).modulate = NeonPalette.NEON_PINK if dirty else Color.WHITE


func set_history(can_undo: bool, can_redo: bool) -> void:
	if _top.is_empty():
		return
	(_top["undo"] as Button).disabled = not can_undo
	(_top["redo"] as Button).disabled = not can_redo


func add_extra(node: Control) -> void:
	if node is BudgetBar:
		node.visible = false
		add_child(node)
		return
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if node is FlowContainer:
		(node as FlowContainer).alignment = FlowContainer.ALIGNMENT_BEGIN
		node.add_theme_constant_override("v_separation", 3)
	(_props["params"] as VBoxContainer).add_child(node)
