class_name BuildContextBar
extends PanelContainer
## Context bar bottom centre of the map editor: shows only what the active tool needs.
## Catalog tools get search, kind filter and a card strip; every tool can hang its own bar
## ([RoadBar], [TerrainBar], [HouseBar] …) into the slot. Without content the bar hides.
## It is only as wide as its content, at most [member max_width].

signal item_chosen(tool_id: StringName, item_key: String)

const CARD_LIMIT := 60
## More kinds than this: only the largest ones get a chip.
const MAX_CHIPS := 6
const ALL := "Alle"

## Widest allowed width (set by [BuildDock] from the screen size).
var max_width := 400.0
var slot := VBoxContainer.new()
## Without a keyboard at hand (Steam Deck) the search field stays hidden; the kind chips stay.
var search_field := true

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
	_scroll.custom_minimum_size.y = BuildDockLayout.CARD.y + 2.0
	_cards.add_theme_constant_override("separation", 3)
	_scroll.add_child(_cards)
	col.add_child(_scroll)
	slot.name = "Leisten"
	slot.theme = UiTheme.build(true)
	slot.add_theme_constant_override("separation", 2)
	col.add_child(slot)


static func _search_box(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NeonPalette.NIGHT_SKY, 0.78 if focused else 0.62)
	sb.border_color = NeonPalette.NEON_CYAN if focused else Color(NeonPalette.NEON_VIOLET, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.anti_aliasing = true
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	return sb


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


## New widest width (screen size or overview map changed).
func set_max_width(w: float) -> void:
	max_width = maxf(w, BuildDockLayout.CARD.x)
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
		var g := str(it.get("kind", ""))
		if not g.is_empty():
			count[g] = int(count.get(g, 0)) + 1
	var out: Array = count.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return count[a] > count[b])
	return out.slice(0, MAX_CHIPS)


func _render_cards() -> void:
	for c: Node in _cards.get_children():
		c.queue_free()
	if not _cards_on:
		refit()
		return
	var shown := 0
	for it: Dictionary in _items():
		if shown >= CARD_LIMIT:
			break
		if _kind != ALL and str(it.get("kind", "")) != _kind:
			continue
		var title := str(it["name"])
		if not _query.is_empty() and title.to_lower().find(_query) < 0:
			continue
		var key := str(it["key"])
		var card := BuildDockLayout.item_card(
			title, BuildDockItems.tex(it), key == _active_key, _on_card.bind(key)
		)
		_cards.add_child(card)
		shown += 1
	var w := shown * (BuildDockLayout.CARD.x + 3.0)
	_scroll.custom_minimum_size.x = clampf(w, BuildDockLayout.CARD.x, max_width)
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


func _items() -> Array:
	if not _items_cache.has(_tool):
		_items_cache[_tool] = BuildDockItems.items_for(_tool)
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
