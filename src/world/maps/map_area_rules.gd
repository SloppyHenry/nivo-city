class_name MapAreaRules
extends RefCounted
## Part of [MapValidator]: painted districts (`viertel`), zones (`zonen`), special places
## (`orte`), further player starts (`starts`) and the optional mode/name of `spieler_start`.
## All keys are optional; older maps without them stay valid.

const MAX_TEXT := 200


static func check(err: Array[String], d: Dictionary) -> void:
	_list(err, d.get("viertel", []), "viertel", MapValidator.MAX_ITEMS, _any)
	_list(err, d.get("zonen", []), "zonen", MapZones.MAX_ZONES, _zone)
	_list(err, d.get("orte", []), "orte", MapPlaces.MAX_PLACES, _place)
	_list(err, d.get("starts", []), "starts", MapStarts.MAX_STARTS, _start)
	var ps: Variant = d.get("spieler_start")
	if ps is Dictionary:
		for line: String in _start_extra(ps as Dictionary):
			err.append("spieler_start: " + line)


static func _list(err: Array[String], v: Variant, what: String, most: int, rule: Callable) -> void:
	if not v is Array or (v as Array).size() > most:
		err.append("%s: Liste erwartet (höchstens %d)" % [what, most])
		return
	for i: int in (v as Array).size():
		var e: Variant = (v as Array)[i]
		if not e is Dictionary:
			err.append("%s[%d]: Objekt erwartet" % [what, i])
			return
		var lines: Array[String] = rule.call(e)
		if not lines.is_empty():
			err.append("%s[%d]: %s" % [what, i, lines[0]])
			return


static func _any(_e: Dictionary) -> Array[String]:
	return []


static func _zone(z: Dictionary) -> Array[String]:
	var err: Array[String] = []
	if not str(z.get("art", "")) in MapZones.KINDS:
		err.append("art: unbekannte Zonenart")
	_text(err, z.get("name", ""), "name")
	_text(err, z.get("stil", ""), "stil")
	var f: Variant = z.get("geschosse", [0.0, float(MapZones.MAX_FLOORS)])
	if (
		not f is Array
		or (f as Array).size() != 2
		or not _nums_in(f as Array, 0.0, MapZones.MAX_FLOORS)
	):
		err.append("geschosse: zwei Zahlen 0 bis %d erwartet" % MapZones.MAX_FLOORS)
	if not _num_in(z.get("dichte", 1.0), 0.0, 1.0):
		err.append("dichte: Zahl 0 bis 1 erwartet")
	_polygon(err, z.get("punkte"))
	return err


static func _place(p: Dictionary) -> Array[String]:
	var err: Array[String] = []
	var kind := str(p.get("art", ""))
	if not kind in MapPlaces.KINDS:
		err.append("art: unbekannte Ortsart")
		return err
	_text(err, p.get("name", ""), "name")
	if MapPlaces.is_area(kind):
		_polygon(err, p.get("punkte"))
		if p.has("richtung") and not _num_in(p["richtung"], -360.0, 360.0):
			err.append("richtung: keine Zahl")
	elif not _num_in(p.get("x"), -MapData.LIMIT, MapData.LIMIT):
		err.append("x: keine Zahl im erlaubten Bereich")
	elif not _num_in(p.get("z"), -MapData.LIMIT, MapData.LIMIT):
		err.append("z: keine Zahl im erlaubten Bereich")
	elif kind == MapPlaces.BERTH and not _num_in(p.get("richtung"), -360.0, 360.0):
		err.append("richtung: keine Zahl")
	return err


static func _start(s: Dictionary) -> Array[String]:
	var err: Array[String] = []
	for k: String in ["x", "z", "rot"]:
		if not _num_in(s.get(k), -MapData.LIMIT, MapData.LIMIT):
			err.append("%s: keine Zahl im erlaubten Bereich" % k)
	err.append_array(_start_extra(s))
	return err


static func _start_extra(s: Dictionary) -> Array[String]:
	var err: Array[String] = []
	if s.has("modus") and not str(s["modus"]) in MapStarts.MODES:
		err.append("modus: auto oder fuss erwartet")
	if s.has("name"):
		_text(err, s["name"], "name")
	return err


static func _polygon(err: Array[String], v: Variant) -> void:
	if not v is Array or (v as Array).size() < 3 or (v as Array).size() > MapZones.MAX_POINTS:
		err.append("punkte: 3 bis %d Punkte erwartet" % MapZones.MAX_POINTS)
		return
	for p: Variant in v as Array:
		if not p is Array or (p as Array).size() != 2:
			err.append("punkte: Paare [x, z] erwartet")
			return
		if not _nums_in(p as Array, -MapData.LIMIT, MapData.LIMIT):
			err.append("punkte: Zahl außerhalb der Karte")
			return


static func _text(err: Array[String], v: Variant, what: String) -> void:
	if not v is String or (v as String).length() > MAX_TEXT:
		err.append("%s: kein gültiger Text" % what)


static func _nums_in(list: Array, lo: float, hi: float) -> bool:
	for e: Variant in list:
		if not _num_in(e, lo, hi):
			return false
	return true


static func _num_in(v: Variant, lo: float, hi: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi
