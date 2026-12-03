class_name ServerPlace
extends RefCounted
## Ort eines Spielers (GI Phase B): `{}` draußen, sonst
## `{"gebaeude": "<gruppe/modell@x,z>" oder "wohnung:<spieler>", "stock": n}`.
## Der Server kennt nur Gebäude und Stockwerk; Mitspieler sieht nur, wer am
## selben Ort ist. Kommt mit `bewegung` (Feld `ort`) und steht im Spielstand.

const MAX_ID := 96
const MAX_FLOOR := 199
const HOME := "wohnung:"


## Geprüfter Ort aus [raw]; {} bei draußen oder Unsinn.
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
	return {"gebaeude": text, "stock": clampi(int(stock), 0, MAX_FLOOR)}


## Ort aus einer Meldung von [player_id]: In eine Wohnung kommt man nur in die
## eigene (vorerst hat jedes Konto genau eine).
static func of_player(raw: Variant, player_id: String) -> Dictionary:
	var place := of(raw)
	return home_of(player_id) if is_home(place) else place


## Gleicher Ort (draußen = draußen)?
static func same(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return a["gebaeude"] == b["gebaeude"] and int(a["stock"]) == int(b["stock"])


## Wohnung von [player_id].
static func home_of(player_id: String) -> Dictionary:
	return {"gebaeude": HOME + player_id, "stock": 0}


static func is_home(place: Dictionary) -> bool:
	return String(place.get("gebaeude", "")).begins_with(HOME)


## "gruppe/modell@x,z" mit ganzzahligen Koordinaten.
static func _is_building(text: String) -> bool:
	var at := text.split("@")
	if at.size() != 2 or at[0].count("/") != 1:
		return false
	var xz := at[1].split(",")
	return xz.size() == 2 and xz[0].is_valid_int() and xz[1].is_valid_int()
