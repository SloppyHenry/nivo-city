class_name BuildContextBar
extends PanelContainer
## Context bar bottom centre of the map editor: shows only what the active tool needs.
## Catalog tools get search, kind filter and a card strip; every tool can hang its own bar
## ([RoadBar], [TerrainBar], [HouseBar] …) into the slot. Without content the bar hides.
## It is only as wide as its content, at most [member max_width].
## Other editors (apartment editor) plug in their own entries, cards and kind order.

signal item_chosen(tool_id: StringName, item_key: String)
## Pointer over a card ([param item_key] "" when it leaves).
signal item_hovered(tool_id: StringName, item_key: String)
## Right click on a card (e.g. mark as favorite).
signal item_alt_pressed(tool_id: StringName, item_key: String)

## Cards at most while no kind is chosen; a chosen kind shows all of its cards.
const CARD_LIMIT := 60
## With more kinds than [constant FEW_KINDS] only the largest ones get a chip.
const MAX_CHIPS := 6
const FEW_KINDS := 9
const ALL := "Alle"

## Widest allowed width (set by [BuildDock] from the screen size).
var max_width := 400.0
## Free strip of the screen (left and right inset) the bar is centred in; negative = unset.
var span := Vector2(-1.0, -1.0)
var slot := VBoxContainer.new()
## Without a keyboard at hand (Steam Deck) the search field stays hidden; the kind chips stay.
var search_field := true
## Entries of a tool: (tool_id) -> Array of {name, key, kind | kinds, …}; default [BuildDockItems].
var item_source: Callable
## Card builder: (entry, active, on_press) -> Button; default [method BuildDockLayout.item_card].
var card_maker: Callable
var card_size := BuildDockLayout.CARD
var max_chips := MAX_CHIPS
## Kinds that always come first when present (e.g. "Favoriten").
var pinned_kinds: Array = []

var _tool: StringName = &""
var _search_on := false
var _cards_on := false
var _query := ""
var _kind := ALL
var _active_key := ""
var _items_cache := {}
var _head := HBoxContainer.new()
var _search := LineEdit.new()
var _chips := HFlowContainer.new()
var _scroll := ScrollContainer.new()
var _cards := HBoxContainer.new()


func _init() -> void:
	name = "Kontextleiste"
	size_flags_vertical = Control.SIZE_SHRINK_END
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	add_child(col)
	_head.add_theme_constant_override("separation", 3)
	col.add_child(_head)
	_search.name = "Suche"
	_search.placeholder_text = "Suchen …"
	_search.custom_minimum_size = Vector2(78.0, 14.0)
	_search.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	_search.add_theme_stylebox_override("normal", _search_box(false))
	_search.add_theme_stylebox_override("focus", _search_box(true))
	_search.text_changed.connect(_on_search)
	_head.add_child(_search)
	_chips.add_theme_constant_override("h_separation", 2)
	_chips.add_theme_constant_override("v_separation", 2)
	_head.add_child(_chips)
	_scroll.name = "Karten"
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	_scroll.custom_minimum_size.y = card_size.y + 2.0
	_cards.add_theme_constant_override("separation", 3)
	_scroll.add_child(_cards)
	col.add_child(_scroll)
	slot.name = "Leisten"
	slot.theme = UiTheme.build(true)
	slot.add_theme_constant_override("separation", 2)
	col.add_child(slot)


static func _search_box(focused: bool) -> StyleBoxFlat:
	return NeonMenuStyle.field(focused, 5.0, 1.0)


## Adds a tool bar to the slot; the bar keeps switching its own visibility.
func add_bar(bar: Control) -> void:
	slot.add_child(bar)
	bar.visibility_changed.connect(refit)


## Shows the catalog parts of [param id]: cards (and search with kind chips).
func show_tool(id: StringName, cards: bool, search: bool) -> void:
	_tool = id
	_cards_on = cards
	_search_on = search
	_kind = ALL
	_query = ""
	_search.text = ""
	_render()


## Reloads the entries of the current tool (favorites or prices changed) and redraws.
func refresh() -> void:
	_items_cache.erase(_tool)
	if _search_on:
		_render_chips()
	_render_cards()


## Keeps the bar between [param left] and [param right] (insets from the screen edges, e.g.
## beside the tool rail); [param width] is the free width.
func place(left: float, right: float, width: float) -> void:
	span = Vector2(left, right)
	var sb := get_theme_stylebox("panel")
	var pad := sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
	set_max_width(width - pad)


## Forgets the entries of every tool (their source changed) and redraws the current one.
func reload_all() -> void:
	_items_cache.clear()
	refresh()


## New widest width (screen size or overview map changed).
func set_max_width(w: float) -> void:
	max_width = maxf(w, card_size.x)
	_render_cards()


## The card of [param key] counts as chosen (e.g. picked in the world).
func mark(key: String) -> void:
	_active_key = key
	_render_cards()


func _render() -> void:
	_head.visible = _search_on
	_search.visible = search_field
	_scroll.visible = _cards_on
	if _search_on:
		_render_chips()
	_render_cards()


func _render_chips() -> void:
	for c: Node in _chips.get_children():
		c.queue_free()
	BuildDockLayout.caption(_chips, "Art")
	for k: String in [ALL] + _kinds():
		_chips.add_child(BuildDockLayout.chip(k, k == _kind, _on_kind.bind(k)))


## Largest kinds of the current tool's entries, sorted by size.
func _kinds() -> Array:
	var count := {}
	for it: Dictionary in _items():
		for g: String in _kinds_of(it):
			count[g] = int(count.get(g, 0)) + 1
	var out: Array = count.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return count[a] > count[b])
	var front: Array = pinned_kinds.filter(func(k: String) -> bool: return count.has(k))
	out = out.filter(func(k: String) -> bool: return not front.has(k))
	return front + out if count.size() <= FEW_KINDS else (front + out).slice(0, max_chips)


## Kinds of an entry: "kinds" (several) or "kind" (one).
static func _kinds_of(it: Dictionary) -> Array:
	if it.has("kinds"):
		return it["kinds"] as Array
	var g := str(it.get("kind", ""))
	return [] if g.is_empty() else [g]


func _render_cards() -> void:
	for c: Node in _cards.get_children():
		c.queue_free()
	if not _cards_on:
		refit()
		return
	var shown := 0
	for it: Dictionary in _items():
		if _kind == ALL and shown >= CARD_LIMIT:
			break
		if _kind != ALL and not _kinds_of(it).has(_kind):
			continue
		var title := str(it["name"])
		var words := "%s %s" % [title, it.get("words", "")]
		if not _query.is_empty() and words.to_lower().find(_query) < 0:
			continue
		_cards.add_child(_card(it, str(it["key"])))
		shown += 1
	_scroll.custom_minimum_size.y = card_size.y + 2.0
	var w := shown * (card_size.x + 3.0)
	_scroll.custom_minimum_size.x = clampf(w, card_size.x, max_width)
	refit()


## Shrinks or grows the bar to its content; hides it without content.
func refit() -> void:
	var any := _cards_on or _search_on
	if _search_on:
		var rest := max_width - (_search.size.x + 3.0 if _search.visible else 0.0)
		_fit_flow(_chips, rest)
	for bar: Node in slot.get_children():
		var c := bar as Control
		if c == null or not c.visible:
			continue
		any = true
		if c is FlowContainer:
			_fit_flow(c, max_width)
		elif c is BoxContainer:
			for n: Node in c.get_children():
				if n is FlowContainer:
					_fit_flow(n as Control, max_width)
	slot.visible = slot.get_children().any(func(n: Node) -> bool: return (n as Control).visible)
	visible = any
	reset_size()
	var strip := get_parent() as Control
	if strip != null:
		strip.reset_size()
		if span.x >= 0.0:  # the reset also shrinks the width: back to the whole free strip
			strip.offset_left = span.x
			strip.offset_right = -span.y


## A flow is as wide as its row, at most [param w]; flows inside it first.
static func _fit_flow(c: Control, w: float) -> void:
	for n: Node in c.get_children():
		if n is FlowContainer:
			_fit_flow(n as Control, w)
	c.custom_minimum_size.x = minf(_row_width(c), w)


## Width of all visible children of [param c] side by side.
static func _row_width(c: Control) -> float:
	var w := 0.0
	var sep := float(c.get_theme_constant("h_separation"))
	for n: Node in c.get_children():
		var k := n as Control
		if k != null and k.visible:
			w += k.get_combined_minimum_size().x + sep
	return w


func _card(it: Dictionary, key: String) -> Button:
	var on := key == _active_key
	var card: Button
	if card_maker.is_valid():
		card = card_maker.call(it, on, _on_card.bind(key)) as Button
	else:
		card = BuildDockLayout.item_card(
			str(it["name"]), BuildDockItems.tex(it), on, _on_card.bind(key)
		)
	var tid := _tool
	card.mouse_entered.connect(func() -> void: item_hovered.emit(tid, key))
	card.mouse_exited.connect(func() -> void: item_hovered.emit(tid, ""))
	card.gui_input.connect(
		func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				item_alt_pressed.emit(tid, key)
	)
	return card


func _items() -> Array:
	if not _items_cache.has(_tool):
		var src := item_source
		_items_cache[_tool] = src.call(_tool) if src.is_valid() else BuildDockItems.items_for(_tool)
	return _items_cache[_tool] as Array


func _on_kind(k: String) -> void:
	_kind = k
	_render_chips()
	_render_cards()


func _on_search(text: String) -> void:
	_query = text.strip_edges().to_lower()
	_render_cards()


func _on_card(key: String) -> void:
	_active_key = key
	item_chosen.emit(_tool, key)
	_render_cards()
