class_name HomeEditorDock
extends Control
## HUD of the apartment editor in the look of the map editor ([BuildDock]): a slim top bar
## (title, apartment, undo/redo, cash, "Fertig"), the tool rail on the left, a context bar
## bottom centre with only what the tool needs, properties on the right only while something
## is selected, and a status line with the tool's keys, running cost, rest and room area.

signal tool_selected(id: StringName)
signal item_chosen(tool_id: StringName, key: String)
signal item_hovered(tool_id: StringName, key: String)
signal wall_kind_chosen(kind: String)
signal undo_pressed
signal redo_pressed
signal done_pressed
signal camera_pressed(action: StringName)

## Tools with catalog cards; value: with search and kind chips.
const CATALOG := {
	&"moebel": true, &"deko": true, &"licht": true, &"oeffnung": true, &"flaeche": true
}
const TOAST_TIME := 3.0
const DECK_SCALE := 1.5

var tools: BuildToolList
var context: BuildContextBar
var props: BuildPropsPanel
var wall_bar := HomeWallBar.new()
var value_panel := HomeValuePanel.new()
var template_panel := HomeTemplatePanel.new()
var mood_panel := HomeMoodPanel.new()
var collection_panel := HomeCollectionPanel.new()
var photo := HomePhoto.new()
## Panel holding the gamepad focus; null = the pad works in the room.
var pad_focus: Control
var ui_scale := 1.0
var _tool: StringName = &"select"
var _top: Dictionary
var _bar: Dictionary
var _right: Dictionary
var _hint_src: Label
var _hint: RichTextLabel
var _hint_shown := ""
var _toast: Label
var _toast_ttl := 0.0
var _warn := ""
var _marquee := Panel.new()


func _ready() -> void:
	name = "HomeEditorDock"
	theme = UiTheme.build()
	ui_scale = DECK_SCALE if PadDevice.is_steam_deck() else 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = HomeEditorFrame.top_bar(
		self, {"undo": undo_pressed.emit, "redo": redo_pressed.emit, "done": done_pressed.emit}
	)
	var title := _top["title"] as Control
	value_panel.attach(self, title.get_parent() as HBoxContainer, title.get_index() + 1)
	template_panel.attach(self, title.get_parent() as HBoxContainer, title.get_index() + 2)
	mood_panel.attach(self, title.get_parent() as HBoxContainer, title.get_index() + 3)
	collection_panel.attach(self, title.get_parent() as HBoxContainer, title.get_index() + 4)
	photo.attach(title.get_parent() as HBoxContainer, title.get_index() + 5)
	tools = BuildToolList.new(HomeEditorItems.TOOLS)
	tools.tool_pressed.connect(_on_tool_pressed)
	BuildDockFrame.rail(self, tools)
	HomeEditorFrame.key_badges(tools)
	_build_context()
	props = BuildDockFrame.properties(self)
	_bar = BuildDockFrame.status_bar(self, Callable())
	_right = HomeEditorFrame.status_right(_bar["row"] as HBoxContainer, camera_pressed.emit)
	_build_hint()
	_toast = HomeEditorFrame.toast(self)
	_marquee.name = "Rahmen"
	_marquee.visible = false
	_marquee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marquee)
	get_viewport().size_changed.connect(_fit)
	_fit()
	set_history(false, false)
	set_tool(&"select")


func _build_context() -> void:
	context = BuildContextBar.new()
	context.item_source = HomeEditorItems.items_for
	context.card_maker = HomeEditorFrame.card
	context.card_size = HomeEditorFrame.CARD
	context.max_chips = 7
	context.pinned_kinds = [HomeEditorItems.OWNED, HomeEditorItems.FAV]
	context.search_field = ui_scale == 1.0
	context.item_chosen.connect(item_chosen.emit)
	context.item_hovered.connect(item_hovered.emit)
	context.item_alt_pressed.connect(_on_fav)
	BuildDockFrame.context(self, context)
	context.add_bar(wall_bar)
	wall_bar.kind_chosen.connect(wall_kind_chosen.emit)


## The status hint is rich text: keys before ":" are lit; a hidden [InputHint] label
## picks the keyboard or the pad text.
func _build_hint() -> void:
	_hint_src = _bar["hint"] as Label
	_hint_src.visible = false
	(_bar["hints"] as HintBar).visible = false
	_hint = RichTextLabel.new()
	_hint.name = "Tasten"
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.clip_contents = true
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.add_theme_font_size_override("normal_font_size", NeonMenuStyle.SIZE_SMALL)
	_hint.add_theme_font_size_override("bold_font_size", NeonMenuStyle.SIZE_SMALL)
	_hint.add_theme_color_override("default_color", NeonPalette.UI_TEXT_DIM)
	var f := UiFonts.sans()
	if f != null:
		_hint.add_theme_font_override("normal_font", f)
	var fb := UiFonts.sans_medium()
	if fb != null:
		_hint.add_theme_font_override("bold_font", fb)
	var row := _hint_src.get_parent()
	row.add_child(_hint)
	row.move_child(_hint, 0)


func _process(delta: float) -> void:
	var want := _warn + "\n" + _hint_src.text
	if want != _hint_shown:
		_hint_shown = want
		_hint.text = HomeEditorHelp.markup(_hint_src.text, _warn)
	if _toast_ttl > 0.0:
		_toast_ttl -= delta
		if _toast_ttl <= 0.0:
			_toast.get_parent().visible = false


## Covers the screen (scaled on a Steam Deck); the context bar keeps clear of the sides.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2.ONE * ui_scale
	size = vp / ui_scale
	var w := size.x - 2.0 * BuildDockLayout.MARGIN
	context.set_max_width(w - 2.0 * (BuildDockLayout.RAIL_W + 2.0 * BuildDockLayout.GAP))


func _on_tool_pressed(id: StringName) -> void:
	set_tool(id)
	tool_selected.emit(id)


func _on_fav(_tool_id: StringName, key: String) -> void:
	var on := HomeEditorItems.toggle_fav(key)
	toast("Favorit gemerkt" if on else "Aus den Favoriten genommen")
	context.refresh()


## Chooses the [param index]-th tool of the rail (digit keys); true if it exists.
func choose_index(index: int) -> bool:
	if index < 0 or index >= HomeEditorItems.TOOLS.size():
		return false
	_on_tool_pressed(HomeEditorItems.TOOLS[index][0] as StringName)
	return true


func current_tool() -> StringName:
	return _tool


func set_tool(id: StringName) -> void:
	_tool = id
	tools.select(id)
	wall_bar.visible = id == &"wand"
	context.show_tool(id, CATALOG.has(id), bool(CATALOG.get(id, false)))
	if pad_focus != null:
		leave_pad_focus()


## Marks the card of [param key] as chosen.
func mark_item(key: String) -> void:
	context.mark(key)


## Keyboard text and pad text (Xbox names) of the status hint; [param warn] (why the
## step would be refused) stands in red in front.
func set_hint(keys_text: String, pad_text: String, warn: String = "") -> void:
	_warn = warn
	InputHint.attach(_hint_src, keys_text, pad_text)


## Selection frame in screen pixels (empty rect hides it); red for selling.
func set_marquee(rect: Rect2, sell: bool = false) -> void:
	_marquee.visible = rect.size.x > 1.0 and rect.size.y > 1.0
	if not _marquee.visible:
		return
	_marquee.position = rect.position / ui_scale
	_marquee.size = rect.size / ui_scale
	var col := NeonPalette.SIGNAL_RED if sell else NeonPalette.NEON_CYAN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col, 0.12)
	sb.border_color = Color(col, 0.9)
	sb.set_border_width_all(1)
	_marquee.add_theme_stylebox_override("panel", sb)


## Result or error for a moment under the top bar.
func toast(text: String, is_error: bool = false) -> void:
	if text.is_empty():
		return
	_toast.text = text
	_toast.add_theme_color_override(
		"font_color", NeonPalette.SIGNAL_RED if is_error else NeonPalette.NEON_GREEN
	)
	_toast.get_parent().visible = true
	_toast_ttl = TOAST_TIME


func set_title(text: String) -> void:
	(_top["title"] as Label).text = text


func set_history(can_undo: bool, can_redo: bool) -> void:
	(_top["undo"] as Button).disabled = not can_undo
	(_top["redo"] as Button).disabled = not can_redo


## Cash in the top bar; [param cost] > 0 shows the cost of the next step and the rest
## (red when the money does not reach), < 0 shows a refund.
## [param stored] > 0: the step places a piece from the storage (nothing is paid).
func set_money(cash: int, cost: int, stored: int = 0) -> void:
	(_top["cash"] as Label).text = "%s CR" % NeonGlassStyle.format_num(cash)
	var cost_l := _right["cost"] as Label
	var rest_l := _right["rest"] as Label
	cost_l.visible = cost != 0 or stored > 0
	rest_l.visible = cost != 0
	if stored > 0:
		cost_l.text = "aus dem Lager (noch %d)" % stored
	if cost > 0:
		cost_l.text = "Kosten %s CR" % NeonGlassStyle.format_num(cost)
		rest_l.text = "Rest %s CR" % NeonGlassStyle.format_num(cash - cost)
		var short := cash < cost
		rest_l.add_theme_color_override(
			"font_color", NeonPalette.SIGNAL_RED if short else NeonPalette.UI_TEXT_DIM
		)
	elif cost < 0:
		cost_l.text = "Erstattung %s CR" % NeonGlassStyle.format_num(-cost)
		rest_l.text = "danach %s CR" % NeonGlassStyle.format_num(cash - cost)
		rest_l.add_theme_color_override("font_color", NeonPalette.NEON_GREEN)


func set_area(m2: float) -> void:
	(_right["area"] as Label).text = ("%.1f m²" % m2).replace(".", ",")


## Lights a camera button (top view, wall mode).
func set_camera_lit(action: StringName, on: bool) -> void:
	var b := (_right["camera"] as Node).get_node_or_null(str(action)) as Button
	if b != null:
		NeonMenuStyle.set_lit(b, on)


func camera_tip(action: StringName, text: String) -> void:
	var b := (_right["camera"] as Node).get_node_or_null(str(action)) as Button
	if b != null:
		b.tooltip_text = text


## Gamepad focus into the context bar or the properties; false without one.
func enter_pad_focus() -> bool:
	var target: Control = null
	if context.visible:
		target = context
	elif props.visible:
		target = props
	if target == null or PadMath.focus_list(target).is_empty():
		return false
	pad_focus = target
	PadMath.focus_first(target)
	return true


func leave_pad_focus() -> void:
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and pad_focus != null and pad_focus.is_ancestor_of(owner):
		owner.release_focus()
	pad_focus = null
