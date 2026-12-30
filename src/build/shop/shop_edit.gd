class_name ShopEdit
extends RefCounted
## The shop the window works on: a house that stands on the map, or the model about to be placed.
## Holds only the changes to the standard; what results from them comes from Rust ([HouseKind]).

## The shop changed (window, preview and tool follow).
signal changed

const FRONT := ShopMotifs.FRONT
const SIDE := ShopMotifs.SIDE
## Field that fixes shop or home by hand.
const KIND := "art"
const KINDS: Array[String] = ["", HouseKind.SHOP, HouseKind.HOME]
const KIND_NAMES: Array[String] = ["Nach Lage", "Laden", "Wohnhaus"]
const COLORS: Array[String] = ["pink", "cyan", "yellow", "green", "orange", "violet"]

var key := ""
## Changes as stored on the map under [constant HouseKind.FIELD].
var changes := {}
## The house on the map; null while a model is set up before it is placed.
var house: GlbPlacement
var _actions: HouseActions
static var _letters := {}


func open_house(actions: HouseActions, p: GlbPlacement) -> void:
	_actions = actions
	house = p
	key = HouseKind.stem(p.group + "/" + p.model)
	changes = p.shop.duplicate(true)


## Set-up of [param model] for the next houses placed.
func open_model(model: String, before: Dictionary) -> void:
	house = null
	key = model
	changes = before.duplicate(true)


## Everything about the shop: geschaeft, wohnungen, vorne, seitlich …
func shop() -> Dictionary:
	if house == null:
		return HouseKind.shop_of_model(key, changes)
	return HouseKind.shop(key, house.transform, changes)


## Model as it stands: the shop or its home version ([HouseStand]).
func model() -> String:
	if house != null:
		return house.group + "/" + house.model
	return key + HouseKind.HOME_END if changes.get(KIND) == HouseKind.HOME else key


func is_home() -> bool:
	return model() != key


## Shop or home fixed by hand; "" = its place decides.
func set_kind(kind: String) -> void:
	_store(KIND, null if kind.is_empty() else kind)


## Sign on [param side] or {} while it is switched off.
func sign_of(side: String) -> Dictionary:
	var s: Variant = shop().get(side)
	return s if s is Dictionary else {}


## The shop spelled out as changes: looks the same at any place.
func shop_as_changes() -> Dictionary:
	var now := shop()
	var out := {"geschaeft": now.get("geschaeft", "")}
	for side: String in [FRONT, SIDE]:
		var s := sign_of(side)
		out[side] = {"an": not s.is_empty()}
		if s.is_empty():
			continue
		out[side].merge({"motiv": s["motiv"], "farbe": s["farbe"]})
		if not str(s["de"]).is_empty():
			out[side]["text"] = s["de"]
	return out


func is_changed(side: String) -> bool:
	return changes.has(side)


func set_business(id: String) -> void:
	_store("geschaeft", id)


func set_flats(on: bool) -> void:
	_store("wohnungen", on)


## One field of a sign: an, motiv, text, farbe; [param value] null = as preselected.
func set_sign(side: String, field: String, value: Variant) -> void:
	var of_side: Dictionary = (changes.get(side, {}) as Dictionary).duplicate()
	if value == null:
		of_side.erase(field)
	else:
		of_side[field] = value
	_store(side, of_side if not of_side.is_empty() else null)


## Reads the house again after undo or redo; false if it is gone.
func reread() -> bool:
	if house == null:
		return true
	if _actions.sync.entry_of(_actions.map, house).is_empty() and not changes.is_empty():
		return false
	changes = house.shop.duplicate(true)
	return true


## The sign as preselected again.
func reset(side: String) -> void:
	_store(side, null)


## Text as a sign can show it: without characters it has no letters for.
static func clean(text: String) -> String:
	if _letters.is_empty():
		var raw := FileAccess.get_file_as_string(ShopSigns.LETTERS)
		_letters = (JSON.parse_string(raw) as Dictionary)["glyphs"]
	var out := ""
	for c: String in text:
		if _letters.has(c):
			out += c
	return out.strip_edges()


func _store(field: String, value: Variant) -> void:
	var next := changes.duplicate(true)
	if value == null:
		next.erase(field)
	else:
		# The business is kept with the first change, so the signs keep matching it.
		if field != KIND and not next.has("geschaeft"):
			next["geschaeft"] = shop()["geschaeft"]
		next[field] = value
	if next.keys() == ["geschaeft"] and field != "geschaeft":
		next.clear()
	if next == changes:
		return
	if house != null:
		var kept := ShopFurnish.apply(_actions, house, next)
		if kept == null:
			return
		house = kept
	changes = next
	changed.emit()
