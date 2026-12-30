class_name InteriorCatalog
extends RefCounted
## Which buildings can be entered: reads `gebaeude.json` (generated, every house
## of the city) and `innenraeume.json` (by hand, wins). Broken entries are skipped
## with a warning.

const PATH := "res://resources/interiors/innenraeume.json"
const CITY := "res://resources/interiors/gebaeude.json"
const ARTS: PackedStringArray = ["laden", "lokal", "dienst", "wohnhaus", "wohnung", "gefaengnis"]

var _entries: Dictionary = {}


## Catalog from [path]; without it both game files.
static func load_file(path := "") -> InteriorCatalog:
	var cat := InteriorCatalog.new()
	if path.is_empty():
		cat._read_path(CITY)
		cat._read_path(PATH)
	else:
		cat._read_path(path)
	return cat


func _read_path(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if data is Dictionary:
		read(data as Dictionary)
	else:
		push_warning("Innenräume: %s nicht lesbar" % path)


## Takes all valid entries from [data] (keys with "_" are notes). Only places that are no house of
## the city name their `art` themselves.
func read(data: Dictionary) -> void:
	for key: Variant in data:
		var k := str(key)
		if k.begins_with("_"):
			continue
		var entry: Variant = data[key]
		if entry is Dictionary and not (entry as Dictionary).has("art"):
			entry["art"] = HouseKind.inside(k)
		if entry is Dictionary and valid(entry as Dictionary):
			_entries[k] = _normalized(entry as Dictionary)
			_entries[k]["geschaeft"] = HouseKind.sales_room(k)
		else:
			push_warning("Innenräume: Eintrag %s ungültig" % k)


## Adds an entry made at runtime (already normalized, e.g. an apartment of a building).
func put(key: String, normalized: Dictionary) -> void:
	_entries[key] = normalized


func has(key: String) -> bool:
	return _entries.has(key)


func keys() -> PackedStringArray:
	return PackedStringArray(_entries.keys())


## Entry {art, ganz, instanz (special location with fade), stock_start,
## tueren: [{name, pos: Vector3 (y > 0: on a plinth), richtung: Vector3}],
## geschaeft ("", [constant HouseKind.SHOP], [constant HouseKind.PUB]: furnishes rooms without
## furniture of their own),
## hof (the outline takes in open ground: at street level only the listed rooms are inside),
## erzeugt (interior generated from rect: Rect2 and etagen)}.
func entry(key: String) -> Dictionary:
	return _entries.get(key, {})


## Required: known `art`, at least one door with numbers x, z and richtung [dx, dz].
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
		var pos := Vector3(float(d["x"]), float(d.get("y", 0.0)), float(d["z"]))
		var deep := float(d.get("tiefe", 0.0))
		doors.append(
			{"name": str(d.get("name", "tuer")), "pos": pos, "richtung": dir, "tiefe": deep}
		)
	var r4: Array = e.get("rect", [0.0, 0.0, 0.0, 0.0])
	var rect := Rect2(float(r4[0]), float(r4[1]), 0.0, 0.0)
	rect.end = Vector2(float(r4[2]), float(r4[3]))
	return {
		"erzeugt": bool(e.get("erzeugt", false)),
		"rect": rect,
		"etagen": int(e.get("etagen", 1)),
		"art": str(e["art"]),
		"ganz": bool(e.get("ganz", false)),
		"hof": bool(e.get("hof", false)),
		"instanz": bool(e.get("instanz", false)),
		"stock_start": int(e.get("stock_start", 0)),
		"tueren": doors,
	}
