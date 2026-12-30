class_name MapValidator
extends RefCounted
## Checks a foreign `karte.json` dictionary for types, limits and sizes before [MapCodec] takes it;
## returns error texts (empty = valid). Never code, never resources: model names are strings.

const MAX_NODES := 100000
const MAX_SEGMENTS := 100000
const MAX_POINTS := 5000
const MAX_ITEMS := 300000
const MAX_TEXT := 200
const MAX_ERRORS := 20
const MAX_SEED := 4294967295.0
const KINDS: Array[String] = ["strasse", "parkweg", "gleis", "bruecke"]
const PLAZA_KINDS: Array[String] = ["bw", "rund"]
const KEY_PATTERN := "^[a-z0-9_]+(/[a-z0-9_]+)+$"


## All errors of dictionary [d]; at most [constant MAX_ERRORS] lines.
static func validate(d: Dictionary) -> Array[String]:
	var err: Array[String] = []
	var ver: Variant = d.get("version")
	if not _is_num(ver) or int(ver) < 1:
		return ["version fehlt oder ist keine Zahl"]
	var why := MapFeatures.problem(d)
	if not why.is_empty():
		return [why]
	_text(err, d.get("name"), "name", true)
	_dict_num(err, d.get("groesse"), ["breite", "tiefe"], "groesse")
	_nums(err, d.get("grenzen"), 4, "grenzen")
	_num(err, d.get("kern_halb"), "kern_halb")
	_seed(err, d.get("startwert"), "startwert")
	_dict_num(err, d.get("spieler_start"), ["x", "z", "rot"], "spieler_start")
	if (
		d.get("spieler_start") is Dictionary
		and (d["spieler_start"] as Dictionary).has("gesetzt")
		and not (d["spieler_start"] as Dictionary)["gesetzt"] is bool
	):
		err.append("spieler_start.gesetzt: kein Wahrheitswert")
	if (
		d.has("max_steigung")
		and not (d["max_steigung"] is Array and (d["max_steigung"] as Array).is_empty())
	):
		_nums(err, d["max_steigung"], 12, "max_steigung")
	var ids := _nodes(err, d.get("knoten"))
	_segments(err, d.get("segmente"), ids)
	_list(err, d.get("gebiete"), "gebiete", _area)
	if d.has("kanal") and not (d["kanal"] is Array and (d["kanal"] as Array).is_empty()):
		_nums(err, d["kanal"], 4, "kanal")
	_list(err, d.get("plaetze"), "plaetze", _plaza)
	_list(err, d.get("tore"), "tore", _point_item)
	_list(err, d.get("wendehammer"), "wendehammer", _point_item)
	_buildings(err, d.get("gebaeude"))
	_greenery(err, d.get("gruen"))
	_list(err, d.get("props"), "props", _prop)
	_list(err, d.get("haltepunkte", []), "haltepunkte", _stop)  # optional, newer maps
	MapAreaRules.check(err, d)  # viertel, zonen, orte, starts
	_terrain(err, d.get("gelaende"))
	err.append_array(MapEnvironment.check_map(d))
	err.append_array(MapMetro.check(d.get(MapMetro.KEY)))
	return err.slice(0, MAX_ERRORS)


## Terrain (v2, optional): check the dimensions and unpack the packed fields once.
static func _terrain(err: Array[String], v: Variant) -> void:
	if v == null or (v is Dictionary and (v as Dictionary).is_empty()):
		return
	if not v is Dictionary:
		err.append("gelaende: kein Wörterbuch")
	elif TerrainCodec.decode(v as Dictionary) == null:
		err.append("gelaende: Maße oder gepackte Felder ungültig")


static func _is_num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= MapData.LIMIT


static func _num(err: Array[String], v: Variant, what: String) -> void:
	if not _is_num(v):
		err.append("%s: keine Zahl im erlaubten Bereich" % what)


## A seed is no coordinate: any 32-bit number, not only ±[constant MapData.LIMIT].
static func _seed(err: Array[String], v: Variant, what: String) -> void:
	if not (v is float or v is int) or not absf(float(v)) <= MAX_SEED:
		err.append("%s: keine Zahl im erlaubten Bereich" % what)


static func _text(err: Array[String], v: Variant, what: String, must: bool = false) -> void:
	if not v is String or (v as String).length() > MAX_TEXT or (must and (v as String).is_empty()):
		err.append("%s: kein gültiger Text" % what)


static func _nums(err: Array[String], v: Variant, count: int, what: String) -> void:
	if not v is Array or (v as Array).size() != count:
		err.append("%s: Liste mit %d Zahlen erwartet" % [what, count])
		return
	for e: Variant in v as Array:
		if not _is_num(e):
			err.append("%s: ungültige Zahl" % what)
			return


static func _dict_num(err: Array[String], v: Variant, keys: Array, what: String) -> void:
	if not v is Dictionary:
		err.append("%s: Objekt erwartet" % what)
		return
	for k: String in keys:
		_num(err, (v as Dictionary).get(k), "%s.%s" % [what, k])


static func _list(err: Array[String], v: Variant, what: String, check: Callable) -> void:
	if not v is Array or (v as Array).size() > MAX_ITEMS:
		err.append("%s: Liste erwartet (höchstens %d)" % [what, MAX_ITEMS])
		return
	for i: int in (v as Array).size():
		var e: Variant = (v as Array)[i]
		if not e is Dictionary:
			err.append("%s[%d]: Objekt erwartet" % [what, i])
		else:
			for line: String in check.call(e):
				err.append("%s[%d]: %s" % [what, i, line])
		if err.size() >= MAX_ERRORS:
			return


static func _nodes(err: Array[String], v: Variant) -> Dictionary:
	var ids := {}
	if not v is Array or (v as Array).size() > MAX_NODES:
		err.append("knoten: Liste erwartet (höchstens %d)" % MAX_NODES)
		return ids
	for i: int in (v as Array).size():
		var n: Variant = (v as Array)[i]
		if not n is Dictionary or not _is_num((n as Dictionary).get("id")):
			err.append("knoten[%d]: ungültig" % i)
			continue
		var node: Dictionary = n
		for k: String in ["x", "z", "y"]:
			_num(err, node.get(k), "knoten[%d].%s" % [i, k])
		if ids.has(int(node["id"])):
			err.append("knoten[%d]: doppelte id %d" % [i, int(node["id"])])
		ids[int(node["id"])] = true
	return ids


static func _segments(err: Array[String], v: Variant, ids: Dictionary) -> void:
	if not v is Array or (v as Array).size() > MAX_SEGMENTS:
		err.append("segmente: Liste erwartet (höchstens %d)" % MAX_SEGMENTS)
		return
	for i: int in (v as Array).size():
		var s: Variant = (v as Array)[i]
		if not s is Dictionary:
			err.append("segmente[%d]: Objekt erwartet" % i)
			continue
		for line: String in _segment(s as Dictionary, ids):
			err.append("segmente[%d]: %s" % [i, line])
		if err.size() >= MAX_ERRORS:
			return


static func _segment(s: Dictionary, ids: Dictionary) -> Array[String]:
	var err: Array[String] = []
	for k: String in ["a", "b"]:
		if not _is_num(s.get(k)) or not ids.has(int(s[k])):
			err.append("%s verweist auf keinen Knoten" % k)
	var cls := str(s.get("class", "?"))
	var known := StreetPlanData.CLASS_NAMES.has(cls)
	if not known and not (s.get("kind") == "gleis" or (s.get("kind") == "bruecke" and cls == "")):
		err.append("unbekannte Klasse")
	if not KINDS.has(str(s.get("kind", ""))):
		err.append("unbekannte Art")
	err.append_array(StreetKind.key_errors(s))
	_text(err, s.get("name", ""), "name")
	var pts: Variant = s.get("points")
	if not pts is Array or (pts as Array).size() > MAX_POINTS:
		err.append("points: Liste erwartet (höchstens %d)" % MAX_POINTS)
		return err
	for p: Variant in pts as Array:
		if not p is Array or (p as Array).size() != 3 or not _all_num(p as Array):
			err.append("points: [x, z, y] erwartet")
			break
	err.append_array(SegmentProfile.errors(s.get(SegmentProfile.KEY, []), MAX_POINTS))
	err.append_array(SegmentTrasse.errors(s.get(SegmentTrasse.KEY)))
	return err


static func _all_num(a: Array) -> bool:
	for e: Variant in a:
		if not _is_num(e):
			return false
	return true


static func _area(a: Dictionary) -> Array[String]:
	var err: Array[String] = []
	_text(err, a.get("name"), "name", true)
	_nums(err, a.get("rect"), 4, "rect")
	var poly: Variant = a.get("polygon", [])
	if not poly is Array or (poly as Array).size() > MAX_POINTS:
		err.append("polygon: Liste erwartet")
		return err
	for p: Variant in poly as Array:
		if not p is Array or (p as Array).size() != 2 or not _all_num(p as Array):
			err.append("polygon: [x, z] erwartet")
			break
	return err


static func _plaza(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	_text(err, p.get("name"), "name")
	if not PLAZA_KINDS.has(str(p.get("kind", ""))):
		err.append("unbekannte Platzart")
	for k: String in ["x", "z", "radius", "rx", "ry", "angle_deg"]:
		_num(err, p.get(k), k)
	return err


static func _point_item(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	_num(err, p.get("x"), "x")
	_num(err, p.get("z"), "z")
	if p.has("radius"):
		_num(err, p["radius"], "radius")
	if p.has("name"):
		_text(err, p["name"], "name")
	return err


static func _prop(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	_text(err, p.get("typ"), "typ", true)
	for k: String in ["x", "z", "rot"]:
		_num(err, p.get(k), k)
	if p.has("text"):
		_text(err, p["text"], "text")
	_num(err, p.get("hoehe", 0.0), "hoehe")
	return err


static func _stop(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	if not str(p.get("art", "")) in StreetStops.KINDS:
		err.append("art: unbekannt")
	for k: String in ["x", "z", "rot"]:
		_num(err, p.get(k), k)
	return err


static func _placed(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	var rx := RegEx.create_from_string(KEY_PATTERN)
	if not p.get("key") is String or rx.search(p["key"]) == null:
		err.append("key: ungültiger Modellname")
	for k: String in ["x", "z", "rot"]:
		_num(err, p.get(k), k)
	return err


static func _removed(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	_num(err, p.get("x"), "x")
	_num(err, p.get("z"), "z")
	return err


static func _buildings(err: Array[String], v: Variant) -> void:
	if not v is Dictionary:
		err.append("gebaeude: Objekt erwartet")
		return
	var b: Dictionary = v
	_list(err, b.get("gesetzt"), "gebaeude.gesetzt", _placed)
	_list(err, b.get("entfernt"), "gebaeude.entfernt", _removed)
	_seed(err, b.get("startwert"), "gebaeude.startwert")


static func _object(o: Dictionary) -> Array[String]:
	var err: Array[String] = []
	var rx := RegEx.create_from_string(KEY_PATTERN)
	if not o.get("key") is String or rx.search(o["key"]) == null:
		err.append("key: ungültiger Modellname")
	for k: String in ["x", "z"]:
		_num(err, o.get(k), k)
	_num(err, o.get("y", 0.0), "y")
	return err


static func _green_area(a: Dictionary) -> Array[String]:
	var pts: Variant = a.get("points")
	if not pts is Array or (pts as Array).size() < 2 or (pts as Array).size() > MAX_POINTS:
		return ["points: mindestens 2 Punkte"]
	return []


static func _greenery(err: Array[String], v: Variant) -> void:
	if not v is Dictionary:
		err.append("gruen: Objekt erwartet")
		return
	_list(err, (v as Dictionary).get("flaechen"), "gruen.flaechen", _green_area)
	_list(err, (v as Dictionary).get("objekte"), "gruen.objekte", _object)
