class_name InteriorCatalog
extends RefCounted
## Welche Gebäude betretbar sind (GI.2): liest `innenraeume.json`. Nur gelistete
## Modelle haben Innenräume; kaputte Einträge werden mit Warnung übersprungen.

const PATH := "res://resources/interiors/innenraeume.json"
const ARTS: PackedStringArray = ["laden", "lokal", "dienst", "wohnhaus", "wohnung", "gefaengnis"]

var _entries: Dictionary = {}


## Katalog aus [path] (Standard: Spieldatei).
static func load_file(path := PATH) -> InteriorCatalog:
	var cat := InteriorCatalog.new()
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if data is Dictionary:
		cat.read(data as Dictionary)
	else:
		push_warning("Innenräume: %s nicht lesbar" % path)
	return cat


## Übernimmt alle gültigen Einträge aus [data] (Schlüssel mit "_" sind Hinweise).
func read(data: Dictionary) -> void:
	for key: Variant in data:
		var k := str(key)
		if k.begins_with("_"):
			continue
		var entry: Variant = data[key]
		if entry is Dictionary and valid(entry as Dictionary):
			_entries[k] = _normalized(entry as Dictionary)
		else:
			push_warning("Innenräume: Eintrag %s ungültig" % k)


func has(key: String) -> bool:
	return _entries.has(key)


func keys() -> PackedStringArray:
	return PackedStringArray(_entries.keys())


## Eintrag {art, ganz, instanz (Sonderort mit Blende), stock_start,
## tueren: [{name, pos: Vector3, richtung: Vector3}]}.
func entry(key: String) -> Dictionary:
	return _entries.get(key, {})


## Pflicht: bekannte `art`, mindestens eine Tür mit Zahlen x, z und richtung [dx, dz].
static func valid(e: Dictionary) -> bool:
	if not ARTS.has(str(e.get("art", ""))):
		return false
	var doors: Variant = e.get("tueren")
	if not doors is Array or (doors as Array).is_empty():
		return false
	for d: Variant in doors:
		if not d is Dictionary:
			return false
		var dd := d as Dictionary
		var r: Variant = dd.get("richtung")
		if not (
			_num(dd.get("x")) and _num(dd.get("z")) and r is Array and (r as Array).size() == 2
		):
			return false
	return true


static func _num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


static func _normalized(e: Dictionary) -> Dictionary:
	var doors: Array[Dictionary] = []
	for d: Dictionary in e["tueren"]:
		var r: Array = d["richtung"]
		var dir := Vector3(float(r[0]), 0.0, float(r[1])).normalized()
		var pos := Vector3(float(d["x"]), 0.0, float(d["z"]))
		doors.append({"name": str(d.get("name", "tuer")), "pos": pos, "richtung": dir})
	return {
		"art": str(e["art"]),
		"ganz": bool(e.get("ganz", false)),
		"instanz": bool(e.get("instanz", false)),
		"stock_start": int(e.get("stock_start", 0)),
		"tueren": doors,
	}
