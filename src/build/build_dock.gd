class_name BuildDock
extends Control
## Map editor HUD in the violet glass look of the main menu ([BuildDockFrame] places it):
## top bar with the "Karte" menu, map name, undo/redo, preview and play; a narrow tool
## rail on the left as the only tool choice; a context bar bottom centre with only what
## the active tool needs; properties on the right only while something is selected;
## a status line with the tool's hint and the pointer position; a foldable overview map.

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
signal map_action(key: String)  ## "Karte" entries `settings`, `here`, `publish`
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
	[&"demolish", "Abreißen", &"trash", 2, false],
]
## Tools with catalog cards in the context bar; value: with search and kind chips.
const CATALOG := {&"house": true, &"green": true, &"district": false, &"stop": false}
## Seconds a message (start tool, gamepad) replaces the tool's hint.
const MESSAGE_TIME := 3.0
## Steam Deck profile: the whole frame larger (7-inch screen, thumbs instead of a mouse).
const DECK_SCALE := 1.5

var tools: BuildToolList
var context: BuildContextBar
var props: BuildPropsPanel
var minimap: PanelContainer
## Panel holding the gamepad focus ([BuildDockPad]); null = the pad works on the map.
var pad_focus: Control
## Control the pad stands on inside [member pad_focus]; a frame marks it.
var pad_item: Control
var _pad_ring := Panel.new()
## "Ansicht" menu of the top bar ([ViewsPanel]); its popup takes the gamepad like the map menu.
var views_menu: MenuButton
## Size factor of the frame: 1, or [constant DECK_SCALE] on a Steam Deck.
var ui_scale := 1.0
var _current_tool: StringName = &"select"
var _top: Dictionary
var _bar: Dictionary
var _map_name := "Karte"
var _dirty := false
var _message_ttl := 0.0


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
	tools.tool_pressed.connect(_on_tool_pressed)
	BuildDockFrame.rail(self, tools)
	context = BuildContextBar.new()
	context.search_field = ui_scale == 1.0
	context.item_chosen.connect(_on_card)
	BuildDockFrame.context(self, context)
	props = BuildDockFrame.properties(self)
	minimap = BuildDockFrame.minimap(self)
	_bar = BuildDockFrame.status_bar(self, toggle_minimap)
	BuildDockFrame.pad_ring(self, _pad_ring)
	for t: Array in TOOLS:
		tools.set_enabled(t[0] as StringName, not bool(t[4]))
	tool_selected.connect(func(_id: StringName) -> void: context.refit.call_deferred())
	get_viewport().size_changed.connect(_fit)
	_fit()
	set_history(false, false)
	set_tool(&"select")


func _menu_callbacks() -> Dictionary:
	return {
		"new": new_map_pressed.emit,
		"open": map_menu_pressed.emit,
		"save": save_pressed.emit,
		"save_as": save_as_pressed.emit,
		"check": check_pressed.emit,
		"versions": versions_pressed.emit,
		"settings": map_action.emit.bind("settings"),
		"here": map_action.emit.bind("here"),
		"publish": map_action.emit.bind("publish"),
		"daylight": daylight_toggled.emit,
		"views": views_pressed.emit,
		"undo": undo_pressed.emit,
		"redo": redo_pressed.emit,
		"preview": preview_pressed.emit,
		"play": play_pressed.emit,
	}


func _process(delta: float) -> void:
	_sync_pad_ring()
	if _message_ttl > 0.0:
		_message_ttl -= delta
		if _message_ttl <= 0.0:
			_show_hint()


## Frame around the control the pad stands on (moves with the bar's layout).
func _sync_pad_ring() -> void:
	var on := pad_focus != null and pad_item != null and is_instance_valid(pad_item)
	_pad_ring.visible = on and pad_item.is_visible_in_tree()
	if _pad_ring.visible:
		var r := pad_item.get_global_rect().grow(1.5 * ui_scale)
		_pad_ring.position = (r.position - global_position) / ui_scale
		_pad_ring.size = r.size / ui_scale


## Covers the screen (scaled by [member ui_scale]); the context bar leaves the overview free.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2.ONE * ui_scale
	size = vp / ui_scale
	var w := size.x - 2.0 * BuildDockLayout.MARGIN
	var side := BuildDockLayout.MINI_SIZE.x if minimap.visible else BuildDockLayout.RAIL_W
	context.set_max_width(w - 2.0 * (side + BuildDockLayout.GAP))
	tools.fit(size.y - BuildDockLayout.SIDE_TOP - BuildDockLayout.BOTTOM - 8.0)


func _on_card(tool_id: StringName, key: String) -> void:
	if _current_tool != tool_id:
		_on_tool_pressed(tool_id)
	catalog_item_chosen.emit(tool_id, key)


func _on_tool_pressed(id: StringName) -> void:
	set_tool(id)
	tool_selected.emit(id)


## Chooses the [param index]-th tool of the rail (digit keys); true if it exists and is usable.
func choose_index(index: int) -> bool:
	if index < 0 or index >= TOOLS.size():
		return false
	var id: StringName = TOOLS[index][0]
	var b := get_tool_button(id)
	if b == null or b.disabled:
		return false
	_on_tool_pressed(id)
	return true


## Short message in the status line (replaces the tool's hint for a moment).
func set_status(text: String) -> void:
	if _bar.is_empty():
		return
	var lbl := _bar["hint"] as Label
	InputHint.attach(lbl, text, text)
	lbl.visible = true
	(_bar["hints"] as HintBar).visible = false
	(_bar["tool"] as Label).visible = false
	_message_ttl = MESSAGE_TIME


## Name of the tool and its hint, for the keyboard or the gamepad (no hover needed).
func _show_hint() -> void:
	var head := tool_name(_current_tool)
	(_bar["tool"] as Label).text = head
	(_bar["tool"] as Label).visible = true
	var hb := _bar["hints"] as HintBar
	hb.set_text_hints(BuildHelp.text_of(_current_tool), BuildHelp.pad_of(_current_tool))
	hb.visible = true
	var lbl := _bar["hint"] as Label
	InputHint.attach(
		lbl,
		head + " · " + BuildHelp.text_of(_current_tool),
		head + " · " + BuildHelp.pad_of(_current_tool)
	)
	lbl.visible = false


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


## Ground point and terrain height under the pointer (null = pointer off the map).
func set_pointer(spot: Variant, height: float) -> void:
	var l := _bar["spot"] as Label
	if spot == null:
		l.text = ""
		return
	var p: Vector2 = spot
	l.text = ("x %d · z %d · Höhe %.1f m" % [roundi(p.x), roundi(p.y), height]).replace(".", ",")


## Frame rate and draw calls; only shown after F3.
func set_debug(text: String) -> void:
	(_bar["debug"] as Label).text = text


func toggle_debug() -> void:
	var l := _bar["debug"] as Label
	l.visible = not l.visible


func toggle_minimap() -> void:
	minimap.visible = not minimap.visible
	NeonMenuStyle.set_lit(_bar["mini"] as Button, minimap.visible)
	_fit()


func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	tools.select(id)
	context.show_tool(id, CATALOG.has(id), bool(CATALOG.get(id, false)))
	if id != &"select":
		props.close()
	if pad_focus != null:
		BuildDockPad.leave(self)
	_message_ttl = 0.0
	_show_hint()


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
