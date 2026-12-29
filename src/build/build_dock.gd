class_name BuildDock
extends Control
## Map editor HUD in the violet glass look ([BuildDockFrame] places it): top bar with "Karte",
## map name, undo/redo, preview and play; a tool rail on the left; a context bar bottom centre
## for the active tool; properties on the right while something is selected; a status line
## with hint and pointer position; a foldable overview map.

signal tool_selected(tool_id: StringName)
signal catalog_item_chosen(tool_id: StringName, item_key: String)
signal undo_pressed
signal redo_pressed
signal play_pressed
signal map_menu_pressed
signal new_map_pressed
signal save_pressed
signal save_as_pressed
signal check_pressed
signal versions_pressed
signal preview_pressed
signal daylight_toggled
signal map_action(key: String)  ## "Karte" entries `settings`, `here`, `publish`, `live`, `weather`
signal views_pressed

## Rail entries: id, name, icon, group, planned. Digits 1…0 follow this order and
## [PadMath] cycles through it. A new group starts a block in the rail. A planned tool
## stays disabled until [method set_tool_bar] hangs its bar in. A new tool needs one
## entry here, a hint in [BuildHelp] and its bar via [method set_tool_bar].
const TOOLS: Array = [
	[&"select", "Auswählen", &"cursor", 0, false],
	[&"street", "Straßen", &"road", 0, false],
	[&"house", "Gebäude", &"home", 0, false],
	[&"district", "Viertel füllen", &"district", 0, false],
	[&"green", "Grün & Deko", &"tree", 0, false],
	[&"terrain", "Gelände", &"terrain", 1, false],
	[&"water", "Wasser", &"water", 1, true],
	[&"zones", "Zonen", &"layers", 1, true],
	[&"places", "Orte", &"map", 2, true],
	[&"start", "Spielerstart", &"flag", 2, false],
	[&"stop", "Haltepunkte", &"bus_stop", 2, false],
	[&"metro", "U-Bahn", &"subway", 2, true],
	[&"demolish", "Abreißen", &"trash", 3, true],
]
## Tools with catalog cards in the context bar; value: with search and kind chips.
const CATALOG := {&"house": true, &"green": true, &"district": false, &"stop": false}
## Steam Deck profile: the whole frame larger (7-inch screen, thumbs instead of a mouse).
const DECK_SCALE := 1.5

var tools: BuildToolList
var context: BuildContextBar
var props: BuildPropsPanel
## Window of a shop ([BuildShops]); null in editors without shops.
var shop: ShopPanel
var minimap: PanelContainer
## Panel holding the gamepad focus ([BuildDockPad]); null = the pad works on the map.
var pad_focus: Control
var pad_item: Control  # control the pad stands on in pad_focus; BuildDockFrame frames it
## "Ansicht" menu of the top bar ([ViewsPanel]); its popup takes the gamepad like the map menu.
var views_menu: MenuButton
## Size factor of the frame: 1, or [constant DECK_SCALE] on a Steam Deck.
var ui_scale := 1.0
## Status line: hint of the tool, messages.
var hints := BuildDockHints.new()
var _current_tool: StringName = &"select"
var _top: Dictionary
var _bar: Dictionary
var _map_name := "Karte"
var _dirty := false


## Connects the signals in this order: play, undo, redo, tool, map menu, check.
func connect_all(callbacks: Array) -> void:
	var signals := [
		play_pressed, undo_pressed, redo_pressed, tool_selected, map_menu_pressed, check_pressed
	]
	for i: int in mini(callbacks.size(), signals.size()):
		signals[i].connect(callbacks[i])


func _ready() -> void:
	theme = UiTheme.build()
	ui_scale = DECK_SCALE if PadDevice.is_steam_deck() else 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = BuildDockFrame.top_bar(self, _menu_callbacks())
	tools = BuildToolList.new(TOOLS)
	tools.tool_pressed.connect(take_tool)
	BuildDockFrame.rail(self, tools, 0.0)
	context = BuildContextBar.new()
	context.search_field = ui_scale == 1.0
	context.item_chosen.connect(_on_card)
	BuildDockFrame.context(self, context)
	props = BuildDockFrame.properties(self)
	minimap = BuildDockFrame.minimap(self)
	_bar = BuildDockFrame.status_bar(self, toggle_minimap)
	hints.setup(self, _bar)
	for t: Array in TOOLS:
		tools.set_enabled(t[0] as StringName, not bool(t[4]))
	tool_selected.connect(func(_id: StringName) -> void: context.refit.call_deferred())
	get_viewport().size_changed.connect(_fit)
	_fit()
	set_history(false, false)
	set_tool(&"select")


func _menu_callbacks() -> Dictionary:
	var cb := {
		"new": new_map_pressed.emit,
		"open": map_menu_pressed.emit,
		"save": save_pressed.emit,
		"save_as": save_as_pressed.emit,
		"check": check_pressed.emit,
		"versions": versions_pressed.emit,
		"daylight": daylight_toggled.emit,
		"views": views_pressed.emit,
		"undo": undo_pressed.emit,
		"redo": redo_pressed.emit,
		"preview": preview_pressed.emit,
		"play": play_pressed.emit,
	}
	for key: String in ["settings", "here", "publish", "live", "weather"]:
		cb[key] = map_action.emit.bind(key)
	return cb


func _process(delta: float) -> void:
	hints.process(delta)


## Covers the screen (scaled by [member ui_scale]); the context bar lies between the tool
## rail and the overview map, so neither is ever covered.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2.ONE * ui_scale
	size = vp / ui_scale
	var left := BuildDockLayout.MARGIN + BuildDockLayout.RAIL_W + BuildDockLayout.GAP
	var right := BuildDockLayout.MARGIN
	if minimap.visible:
		right += BuildDockLayout.MINI_SIZE.x + BuildDockLayout.GAP
	context.place(left, right, size.x - left - right)
	tools.fit(size.y - BuildDockLayout.SIDE_TOP - BuildDockLayout.BOTTOM - 8.0)


func _on_card(tool_id: StringName, key: String) -> void:
	if _current_tool != tool_id:
		take_tool(tool_id)
	catalog_item_chosen.emit(tool_id, key)


## Takes tool [param id] (rail, keys, picked element); always true.
func take_tool(id: StringName) -> bool:
	set_tool(id)
	tool_selected.emit(id)
	return true


## Chooses the [param index]-th tool of the rail (digit keys); true if it exists and is usable.
func choose_index(index: int) -> bool:
	if index < 0 or index >= TOOLS.size():
		return false
	var id: StringName = TOOLS[index][0]
	var b := get_tool_button(id)
	if b == null or b.disabled:
		return false
	return take_tool(id)


## Short message in the status line (replaces the tool's hint for a moment).
func set_status(text: String) -> void:
	hints.message(text)


## Popup of the "Karte" menu in the top bar.
func map_popup() -> PopupMenu:
	return (_top["menu"] as MenuButton).get_popup()


## Row of the top bar and the place of the "Karte" menu in it (more menus go after it).
func top_row() -> HBoxContainer:
	return (_top["menu"] as Control).get_parent() as HBoxContainer


func map_menu_index() -> int:
	return (_top["menu"] as Control).get_index()


func open_map_menu() -> void:
	(_top["menu"] as MenuButton).show_popup()
	map_popup().set_focused_item(0)


func toggle_minimap() -> void:
	minimap.visible = not minimap.visible
	NeonMenuStyle.set_lit(_bar["mini"] as Button, minimap.visible)
	_fit()


## Closes what is open on the right (a page of the shop window first); true if anything was.
func close_side() -> bool:
	return (shop != null and shop.close()) or props.close()


func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	tools.select(id)
	context.show_tool(id, CATALOG.has(id), bool(CATALOG.get(id, false)))
	if id != &"select":
		props.close()
	if shop != null:
		shop.shut()
	if pad_focus != null:
		BuildDockPad.leave(self)
	hints.show()


## Hangs the bar of a (new) tool into the context bar and makes the tool usable.
func set_tool_bar(id: StringName, bar: Control) -> void:
	context.add_bar(bar)
	tools.set_enabled(id, true)


func get_tool_button(id: StringName) -> Button:
	return tools.buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


## Map name in the top bar with a mark for unsaved changes.
func set_map_title(map_name: String) -> void:
	_map_name = map_name
	_sync_title()


func set_dirty(dirty: bool) -> void:
	_dirty = dirty
	_sync_title()


func _sync_title() -> void:
	if not _top.is_empty():
		(_top["title"] as Label).text = _map_name + (" · geändert" if _dirty else "")


func set_history(can_undo: bool, can_redo: bool) -> void:
	if _top.is_empty():
		return
	(_top["undo"] as Button).disabled = not can_undo
	(_top["redo"] as Button).disabled = not can_redo


## Bars of the existing tools ([RoadBar], [TerrainBar], [HouseBar]); the budget bar stays hidden.
func add_extra(node: Control) -> void:
	if node is BudgetBar:
		node.visible = false
		add_child(node)
		return
	context.add_bar(node)
