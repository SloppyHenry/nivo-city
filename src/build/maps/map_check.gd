class_name MapCheck
extends RefCounted
## Map check of the editor: findings {id, severity, text, where} with severity `fehler` or
## `hinweis`; `where` is [constant Vector2.INF] without a place. The rules over the whole
## map run natively (`MapCheckNative`, texts in [MapCheckText]); without the library
## [MapCheckLegacy] checks start, network and grades. Nothing blocks: errors are only shown.
##
## Two halves so the editor can check in the background ([MapCheckJob]):
## [method prepare] reads the map on the main thread, [method finish] runs anywhere.

const NATIVE := &"MapCheckNative"
const MIN_HOUSES := 20

## Can be switched off in tests (GDScript fallback).
static var native_enabled := true


static func native() -> bool:
	return native_enabled and ClassDB.class_exists(NATIVE)


## Everything in one go (tests, save and play hints). [param field] is the live terrain;
## without it the map's own terrain is decoded. [param extra_bytes]: size of the image files
## that go into the map bundle next to `karte.json`.
static func run(
	map: MapData, generated_count: int = -1, field: HeightField = null, extra_bytes: int = 0
) -> Array[Dictionary]:
	return finish(prepare(map, generated_count, field, extra_bytes))


## Main-thread part: a snapshot of the map and the packed input of the native check.
static func prepare(
	map: MapData, generated_count: int = -1, field: HeightField = null, extra_bytes: int = 0
) -> Dictionary:
	var pre: Array[Dictionary] = []
	var job := {"pre": pre}
	if map == null:
		_note(job["pre"], &"datei", &"fehler", "Keine Karte geladen.")
		return job
	job["doc"] = MapCodec.to_dict(map).duplicate(true)
	job["extra"] = extra_bytes
	job["needs"] = map.needs.duplicate()
	if field == null and not map.terrain.is_empty():
		field = TerrainCodec.decode(map.terrain)
	if native():
		job["input"] = MapCheckPack.pack(map, field)
		if MapMetro.used(map.metro) and ClassDB.class_exists(MapMetro.NATIVE):
			job["metro"] = JSON.stringify(map.metro, "", true, true)
			job["around"] = MetroSurroundings.of(map, field)
	else:
		MapCheckLegacy.rules(map, job["pre"])
	if map.buildings_placed.size() + maxi(generated_count, 0) < MIN_HOUSES:
		var text := "Zu wenig Häuser: unter %d." % MIN_HOUSES
		_note(job["pre"], &"zu_wenig_haeuser", &"hinweis", text)
	var budget := MapBudget.measure(map, generated_count)
	var pct := float(budget["werte"].get("gesamt", 0.0))
	if pct > MapBudget.ERROR_PERCENT:
		_note(job["pre"], &"budget", &"fehler", "Budget überschritten: %s" % budget["text"])
	elif pct >= MapBudget.WARN_PERCENT:
		_note(job["pre"], &"budget", &"hinweis", "Budget knapp: %s" % budget["text"])
	return job


## Thread-safe part: file check, native rules and bundle size; errors first.
static func finish(job: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var doc: Dictionary = job.get("doc", {})
	if not doc.is_empty():
		var err := MapValidator.validate(doc)
		if not err.is_empty():
			_note(out, &"ungueltig", &"fehler", "Karte ungültig: %s" % err[0])
		_check_size(doc, int(job.get("extra", 0)), out)
		_check_features(doc, job.get("needs", []) as Array, MapFeatures.KNOWN, out)
		_check_shops(doc, out)
	if job.has("input"):
		var raw: PackedFloat32Array = ClassDB.class_call_static(NATIVE, &"run", job["input"])
		out.append_array(_beyond_yards(MapCheckText.findings(raw), doc))
	if job.has("metro"):
		_check_metro(job["metro"] as String, job["around"] as Dictionary, out)
	out.append_array(job["pre"] as Array[Dictionary])
	return sorted(out)


## Changes to shops that do not fit; the game shows the standard instead.
static func _check_shops(doc: Dictionary, out: Array[Dictionary]) -> void:
	for b: Dictionary in (doc.get("gebaeude", {}) as Dictionary).get("gesetzt", []):
		var changes := BuildingOverrides.shop_of(b)
		if changes.is_empty():
			continue
		for text: String in HouseKind.check(str(b["key"]), changes):
			var where := Vector2(float(b["x"]), float(b["z"]))
			_note(out, &"laden", &"hinweis", "Laden: %s" % text, where)


## [param found] without halls in the yard of an industrial business: the whole block is one
## fenced business with its gate at the street ([IndustryBusinesses]), as the planner builds it.
## The same holds for what stands on an airfield ([method AirportModels.needs_no_street]).
static func _beyond_yards(found: Array[Dictionary], doc: Dictionary) -> Array[Dictionary]:
	var yards := {}
	for b: Dictionary in (doc.get("gebaeude", {}) as Dictionary).get("gesetzt", []):
		var at := Vector2(float(b["x"]), float(b["z"]))
		var key := str(b["key"])
		var hall := IndustryBusinesses.has_model(key) and _in_industry(doc, at)
		if hall or AirportModels.needs_no_street(key):
			yards[at.round()] = true
	return found.filter(
		func(f: Dictionary) -> bool:
			return f["id"] != &"haus_ohne_strasse" or not yards.has((f["where"] as Vector2).round())
	)


static func _in_industry(doc: Dictionary, at: Vector2) -> bool:
	for area: Dictionary in doc.get("gebiete", []):
		if not IndustryBusinesses.is_industry(str(area["name"])):
			continue
		var r: Array = area["rect"]
		var from := Vector2(minf(r[0], r[2]), minf(r[1], r[3]))
		if Rect2(from, Vector2(absf(r[2] - r[0]), absf(r[3] - r[1]))).has_point(at):
			return true
	return false


## Findings of the subway [param json] (rules in `metro/check.rs`).
static func _check_metro(json: String, around: Dictionary, out: Array[Dictionary]) -> void:
	var metro: RefCounted = ClassDB.instantiate(MapMetro.NATIVE)
	if not (metro.call(&"read", json) as PackedStringArray).is_empty():
		return  # already reported as an invalid map
	for f: Dictionary in metro.call(&"check", around, null):
		var sev := &"fehler" if bool(f["error"]) else &"hinweis"
		var text := ("%s %s" % [f["text"], f["advice"]]).strip_edges()
		_note(out, StringName(str(f["id"])), sev, text, f["where"] as Vector2)


## Errors before hints; otherwise in the order found.
static func sorted(list: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sev: StringName in [&"fehler", &"hinweis"]:
		for e: Dictionary in list:
			if e.get("severity") == sev:
				out.append(e)
	return out


## The map must fit into a map bundle ([constant MapBundle.MAX_BYTES], `karte.json` as saved
## plus the image files).
static func _check_size(doc: Dictionary, extra: int, out: Array[Dictionary]) -> void:
	var bytes := JSON.stringify(doc, "\t", false).to_utf8_buffer().size() + extra
	if bytes > MapBundle.MAX_BYTES:
		var mb := float(bytes) / 1048576.0
		var limit := float(MapBundle.MAX_BYTES) / 1048576.0
		var size := ("%.1f" % mb).replace(".", ",")
		var text := "Karte zu groß für das Kartenbündel: %s MB von %d MB." % [size, roundi(limit)]
		_note(out, &"zu_gross", &"fehler", text)


## A map that needs a feature this game doesn't know is reported, never changed. Checks the
## list read from the file ([member MapData.needs]) and the one the content implies (`braucht`
## of [param doc], what a save would write).
static func _check_features(
	doc: Dictionary, needs: Array, known: Array, out: Array[Dictionary]
) -> void:
	var all: Array[String] = []
	var listed: Variant = doc.get("braucht", [])
	for f: Variant in (listed as Array if listed is Array else []) + needs:
		if not str(f) in all:
			all.append(str(f))
	for f: String in all:
		if not f in known:
			var text := "Karte braucht das Merkmal „%s“, das dieses Spiel nicht kennt." % str(f)
			_note(out, &"merkmal_unbekannt", &"fehler", text)


static func _note(
	out: Array[Dictionary], id: StringName, sev: StringName, text: String, where := Vector2.INF
) -> void:
	out.append({"id": id, "severity": sev, "text": text, "where": where})


static func has_errors(list: Array[Dictionary]) -> bool:
	return error_count(list) > 0


static func error_count(list: Array[Dictionary]) -> int:
	var n := 0
	for e: Dictionary in list:
		if e.get("severity") == &"fehler":
			n += 1
	return n


## Short line for the status bar after saving or before playing; "" without errors.
static func summary(list: Array[Dictionary]) -> String:
	var n := error_count(list)
	if n == 0:
		return ""
	if n == 1:
		return "Karte hat 1 Fehler (P zeigt ihn)."
	return "Karte hat %d Fehler (P zeigt die Liste)." % n
