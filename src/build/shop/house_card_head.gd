class_name HouseCardHead
extends HBoxContainer
## Head of the house cards in the map editor: shops, homes or special buildings, the quarter
## and a search. [BuildContextBar] asks [method passes] for every card.

signal changed

const KINDS: Array[String] = ["", HouseKind.SHOP, HouseKind.HOME, HouseKind.SPECIAL]
const NAMES: Array[String] = ["Alle", "Läden", "Wohnhäuser", "Sonderbauten"]
const EVERYWHERE := "Alle Viertel"
const SEGMENT_W := 54.0
const QUARTER_W := 84.0
const SEARCH_W := 96.0

var kind := ""
var quarter := ""
var query := ""
var _segments: PanelContainer
var _quarters := OptionButton.new()
var _search := LineEdit.new()


func _init() -> void:
	name = "Hauskopf"
	add_theme_constant_override("separation", 5)
	_segments = ShopUi.segments(NAMES, 0, SEGMENT_W, pick_kind)
	add_child(_segments)
	BuildDockLayout.spacer(self)
	ShopUi.text(self, "Viertel", NeonPalette.UI_TEXT_DIM)
	_quarters.name = "Viertel"
	_quarters.focus_mode = Control.FOCUS_NONE
	_quarters.custom_minimum_size = Vector2(QUARTER_W, ShopUi.H)
	_quarters.fit_to_longest_item = false
	_quarters.clip_text = true
	_quarters.item_selected.connect(_on_quarter)
	_dress(_quarters)
	add_child(_quarters)
	_search.name = "Suche"
	_search.placeholder_text = "Suchen"
	_search.custom_minimum_size = Vector2(SEARCH_W, ShopUi.H)
	_dress(_search)
	_search.add_theme_stylebox_override("focus", ShopUi.flat(0.18))
	_search.text_changed.connect(_on_search)
	add_child(_search)


## Without a keyboard at hand (Steam Deck) there is no search field.
func set_searchable(on: bool) -> void:
	_search.visible = on


## Offers the quarters found in [param entries].
func offer(entries: Array) -> void:
	var names := {}
	for it: Dictionary in entries:
		names[str(it.get("kind", ""))] = true
	var sorted: Array = names.keys()
	sorted.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	_quarters.clear()
	_quarters.add_item(EVERYWHERE)
	for n: String in sorted:
		_quarters.add_item(n)
	_quarters.select(maxi(sorted.find(quarter) + 1, 0))


## Whether card [param it] is shown.
func passes(it: Dictionary) -> bool:
	if not kind.is_empty() and str(it.get("house", "")) != kind:
		return false
	if not quarter.is_empty() and str(it.get("kind", "")) != quarter:
		return false
	var words := "%s %s" % [it["name"], it.get("words", "")]
	return query.is_empty() or words.to_lower().contains(query)


## Everything is shown: too many cards at once.
func is_open() -> bool:
	return kind.is_empty() and quarter.is_empty() and query.is_empty()


func pick_kind(i: int) -> void:
	kind = KINDS[i]
	ShopUi.choose_segment(_segments, i)
	changed.emit()


func _on_quarter(i: int) -> void:
	quarter = "" if i == 0 else _quarters.get_item_text(i)
	changed.emit()


func _on_search(text: String) -> void:
	query = text.strip_edges().to_lower()
	changed.emit()


static func _dress(c: Control) -> void:
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	for state: String in ["normal", "hover", "pressed"]:
		c.add_theme_stylebox_override(state, ShopUi.flat(0.10 if state == "normal" else 0.16))
