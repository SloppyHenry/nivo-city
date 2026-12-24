class_name ServerPlace
extends RefCounted
## A player's place: `{}` outdoors, otherwise
## `{"gebaeude": "<group/model@x,z>" or "wohnung:<player>", "stock": n}`.
## The server only knows building and floor; other players are only visible to those
## in the same place. Comes with `bewegung` (field `ort`) and is stored in the save game.

const MAX_ID := 96
const MAX_FLOOR := 199
const HOME := "wohnung:"


## Validated place from [raw]; {} for outdoors or nonsense.
static func of(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var id: Variant = d.get("gebaeude")
	var stock: Variant = d.get("stock")
	if not id is String or not (stock is int or stock is float):
		return {}
	var text := String(id)
	if text.is_empty() or text.length() > MAX_ID or not is_finite(float(stock)):
		return {}
	if not (text.begins_with(HOME) or _is_building(text)):
		return {}
	var out := {"gebaeude": text, "stock": clampi(int(stock), 0, MAX_FLOOR)}
	return MetroPlace.with_spot(out, d.get("lage")) if MetroPlace.is_metro(out) else out


## Place from a report by [player_id]: `wohnung:` without an owner id defaults to
## [player_id]'s own apartment; `wohnung:<owner>` allows visiting another player's home.
static func of_player(raw: Variant, player_id: String) -> Dictionary:
	var place := of(raw)
	if not is_home(place):
		return place
	var owner := String(place["gebaeude"]).trim_prefix(HOME).strip_edges()
	return home_of(player_id if owner.is_empty() else owner)


## Same place (outdoors = outdoors)? The subway belongs to outdoors: one sees others on the
## stairs, the platform and in the train.
static func same(a: Dictionary, b: Dictionary) -> bool:
	a = {} if MetroPlace.is_metro(a) else a
	b = {} if MetroPlace.is_metro(b) else b
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return a["gebaeude"] == b["gebaeude"] and int(a["stock"]) == int(b["stock"])


## Apartment of [player_id].
static func home_of(player_id: String) -> Dictionary:
	return {"gebaeude": HOME + player_id, "stock": 0}


static func is_home(place: Dictionary) -> bool:
	return String(place.get("gebaeude", "")).begins_with(HOME)


## "group/model@x,z" with integer coordinates.
static func _is_building(text: String) -> bool:
	var at := text.split("@")
	if at.size() != 2 or at[0].count("/") != 1:
		return false
	var xz := at[1].split(",")
	return xz.size() == 2 and xz[0].is_valid_int() and xz[1].is_valid_int()
