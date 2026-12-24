class_name VinylList
extends RefCounted
## The vinyls there are: motifs with names, groups, prices and colours from Rust
## (`tuning_vinyl.rs`, made by tools/tuning/vinyls.py) and the layers of a build plan as the
## shader draws them ([CarVinyl]).

## Race numbers `zahl_0` to `zahl_99`, put together from the digits.
const NUMBER := "zahl_"
const NUMBERS := 100
const NUMBER_COLOURS: Array[String] = ["#f4f7ff"]
## Groups that are not in the list of the drawn motifs: id, German and English name.
const MORE_GROUPS: Array = [
	["schrift", "Schriftzüge", "Lettering"],
	["zahlen", "Startnummern", "Race Numbers"],
	["klassiker", "Klassiker", "Classics"],
]

static var _data: Dictionary = {}
static var _motifs: Dictionary = {}


## The whole list as `tuning_vinyl.rs` gives it; {} without the library.
static func data() -> Dictionary:
	if _data.is_empty():
		_data = TuningRules.vinyls()
		for m: Dictionary in _data.get("motive", []):
			_motifs[str(m["id"])] = m
	return _data


## Motif [param id]: name, group, colours …; {} if there is none.
static func motif(id: String) -> Dictionary:
	data()
	if _motifs.has(id):
		return _motifs[id]
	var n := id.trim_prefix(NUMBER)
	if not id.begins_with(NUMBER) or not n.is_valid_int() or _data.is_empty():
		return {}
	return {"id": id, "name_de": "Nr. " + n, "name_en": "No. " + n, "farben": NUMBER_COLOURS}


## Groups in the order of the workshop: [[id, name], …].
static func groups() -> Array:
	var out: Array = []
	for g: Dictionary in data().get("gruppen", []):
		out.append([str(g["id"]), named(g)])
	var english := _english()
	for g: Array in MORE_GROUPS:
		out.append([g[0], g[2] if english else g[1]])
	return out


## Motif ids of group [param group].
static func of_group(group: String) -> Array[String]:
	var out: Array[String] = []
	if group == "zahlen":
		for n: int in NUMBERS:
			out.append(NUMBER + str(n))
		return out
	for m: Dictionary in data().get("motive", []):
		if m["gruppe"] == group:
			out.append(str(m["id"]))
	return out


static func group_of(id: String) -> String:
	return "zahlen" if id.begins_with(NUMBER) else str(motif(id).get("gruppe", ""))


## The name of a motif or group in the player's language.
static func named(entry: Dictionary) -> String:
	return str(entry.get("name_en" if _english() else "name_de", ""))


## How many colours motif [param id] has.
static func colours(id: String) -> int:
	return (motif(id).get("farben", []) as Array).size()


## Layers of [param plan] for [CarVinyl]: `art`, `farben` (three, "" = by contrast), `ecke`,
## `zeichen`, `an`, `zahl`. Unknown motifs are left out.
static func layers(plan: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in plan.get("lagen", []):
		var wish: Dictionary = raw if raw is Dictionary else {}
		var m := motif(str(wish.get("motiv", "")))
		if m.is_empty() or out.size() == 3:
			continue
		out.append(_layer(m, wish.get("farben", [])))
	return out


static func _layer(m: Dictionary, wishes: Array) -> Dictionary:
	var shown: Array[String] = ["", "", ""]
	var own: Array = m["farben"]
	for i: int in shown.size():
		var wish := str(wishes[i]) if i < wishes.size() else ""
		shown[i] = wish if not wish.is_empty() else str(own[mini(i, own.size() - 1)])
	var out := {"art": int(m.get("muster", CarVinyl.LETTERS)), "farben": shown}
	var id := str(m["id"])
	if id.begins_with(NUMBER):
		out["zahl"] = true
		out["zeichen"] = Array(id.trim_prefix(NUMBER).split("")).map(
			func(d: String) -> Vector4: return _rect(_data["ziffern"][int(d)])
		)
	elif m.has("schrift"):
		out["zeichen"] = [_rect(m["schrift"])]
	if m.has("feld"):
		out["art"] = CarVinyl.MOTIF
		out["ecke"] = corner(int(m["feld"]))
		var at: Array = m.get("schrift_an", [0, 0])
		out["an"] = Vector2(at[0], at[1])
	return out


## Upper left pixel of motif place [param cell] in the atlas.
static func corner(cell: int) -> Vector4:
	var row := int(_data["seite"]) + int(_data["oben"])
	var columns := int(_data["spalten"])
	return Vector4(cell % columns * int(_data["breite"]), cell / columns * row, 0.0, 0.0)


static func _rect(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3])


static func _english() -> bool:
	return TranslationServer.get_locale().to_lower().begins_with("en")
