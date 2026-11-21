extends SceneTree
## Headless-Gebäude-Server für den Browser-Straßeneditor: liest JSON-Befehle von
## stdin (eine Zeile pro Befehl) und antwortet mit einer JSON-Zeile auf stdout.

const PLAN_PATH := "res://resources/city/street_plan.json"
## Größte Anfragezeile (Bytes); `taken` kann viele Grundrisse enthalten.
const LINE_MAX := 8 * 1024 * 1024

var _plan: StreetPlanData
var _graph: StreetGraph
var _bands: Array[BuildingSnap.Band] = []
var _rect_cache: Dictionary = {}
var _net_mtime: int = 0
var _bestand: Array = []
var _bestand_polys: Array[PackedVector2Array] = []


func _initialize() -> void:
	ProjectSettings.set_setting("application/run/flush_stdout_on_print", true)
	_load_net()
	if _plan == null:
		return
	print(JSON.stringify({"bereit": true}))
	_loop()


func _load_net() -> void:
	var ground := GroundHeight.new()
	_plan = StreetPlanData.load_file(PLAN_PATH, ground)
	if _plan == null:
		push_error("Gebäude-Server: Plan konnte nicht geladen werden.")
		quit(1)
		return
	_graph = StreetGraph.build(_plan)
	_bands = BuildingSnap.bands_of(_graph)

	var opath := StreetOverrides.path_for(PLAN_PATH)
	_net_mtime = int(FileAccess.get_modified_time(ProjectSettings.globalize_path(opath)))


## Eine Zeile je Aufruf (ohne Zeilenumbruch); leere Zeile oder EOF beendet.
func _loop() -> void:
	while true:
		var line := OS.read_string_from_stdin(LINE_MAX).strip_edges()
		if line.is_empty():
			quit()
			return
		_handle_line(line)


func _handle_line(line: String) -> void:
	var netz_neu := false
	var opath := StreetOverrides.path_for(PLAN_PATH)
	var mt := int(FileAccess.get_modified_time(ProjectSettings.globalize_path(opath)))
	if mt != _net_mtime:
		_load_net()
		_bestand = []
		_bestand_polys = []
		netz_neu = true
	var raw: Variant = JSON.parse_string(line)
	if not raw is Dictionary:
		var r0: Dictionary = {"id": 0, "fehler": "kein JSON-Objekt"}
		if netz_neu:
			r0["netz_neu"] = true
		print(JSON.stringify(r0))
		return
	var req: Dictionary = raw as Dictionary
	var id: int = int(req.get("id", 0))
	var cmd := str(req.get("cmd", ""))
	var resp: Dictionary = {"id": id}
	if netz_neu:
		resp["netz_neu"] = true
	match cmd:
		"katalog":
			resp["katalog"] = BuildingCatalog.tabs()
			resp.merge(BuildingCatalog.names_for(resp["katalog"] as Dictionary), true)
		"laden":
			resp["eintraege"] = _laden()
			resp["entfernt"] = _entfernt()
		"einrasten":
			resp.merge(_einrasten(req), true)
		"auffuellen":
			resp["eintraege"] = _auffuellen(req)
		"speichern":
			resp.merge(_speichern(req), true)
		"grundriss":
			resp.merge(_grundriss(req), true)
		"bestand":
			resp["bestand"] = _bestand_laden()
		_:
			resp["fehler"] = "unbekannter Befehl: " + cmd
	print(JSON.stringify(resp))


func _laden() -> Array:
	var path := BuildingOverrides.path_for(PLAN_PATH)
	var entries: Array[Dictionary] = BuildingOverrides.load_entries(path)
	var out: Array = []
	for e: Dictionary in entries:
		var key := str(e.get("key", ""))
		var pos := Vector2(float(e.get("x", 0.0)), float(e.get("z", 0.0)))
		var rot := float(e.get("rot", 0.0))
		var rect := _rect(key)
		var poly := BuildingSnap.footprint(pos, rot, rect)
		var copy: Dictionary = e.duplicate()
		copy["poly"] = _poly(poly)
		out.append(copy)
	return out


func _einrasten(req: Dictionary) -> Dictionary:
	var key := str(req.get("key", ""))
	var x := float(req.get("x", 0.0))
	var z := float(req.get("z", 0.0))
	var turn := float(req.get("turn", 0.0))
	var frei := bool(req.get("frei", false))
	var taken: Array[PackedVector2Array] = _belegt(req.get("taken", []))
	var rect := _rect(key)
	var p := Vector2(x, z)
	var pos: Vector2
	var rot: float
	var free: bool
	var is_corner := false
	if frei:
		pos = BuildingSnap.snap_to_grid(p)
		rot = turn
		var poly := BuildingSnap.footprint(pos, rot, rect)
		free = BuildingSnap.is_free(poly, _bands, taken)
	else:
		var s: Dictionary = BuildingSnap.snap_free(p, rect, _bands, taken, turn)
		pos = s["pos"] as Vector2
		rot = float(s["rot"])
		free = bool(s["free"])
		is_corner = bool(s.get("corner", false))
	var poly := BuildingSnap.footprint(pos, rot, rect)
	return {
		"pos": [_r(pos.x), _r(pos.y)],
		"rot": _r(rot),
		"free": free,
		"corner": is_corner,
		"poly": _poly(poly),
	}


func _auffuellen(req: Dictionary) -> Array:
	var area_raw: Variant = req.get("area", [])
	var area := PackedVector2Array()
	if area_raw is Array:
		for pt: Variant in area_raw:
			if pt is Array and (pt as Array).size() >= 2:
				var arr: Array = pt as Array
				area.append(Vector2(float(arr[0]), float(arr[1])))
	var keys: Array[String] = []
	var keys_raw: Variant = req.get("keys", [])
	if keys_raw is Array:
		for k: Variant in keys_raw:
			keys.append(str(k))
	var taken: Array[PackedVector2Array] = _belegt(req.get("taken", []))
	var rects: Dictionary = {}
	for key: String in keys:
		rects[key] = _rect(key)
	var opts := {"seed": int(req.get("seed", 0)), "info": BuildingFiller.info_for(keys)}
	var result: Array[Dictionary] = BuildingSnap.fill(area, keys, rects, _bands, taken, opts)
	var out: Array = []
	for e: Dictionary in result:
		var key := str(e.get("key", ""))
		var pos := Vector2(float(e.get("x", 0.0)), float(e.get("z", 0.0)))
		var rot := float(e.get("rot", 0.0))
		var rect := _rect(key)
		var poly := BuildingSnap.footprint(pos, rot, rect)
		var copy: Dictionary = e.duplicate()
		copy["poly"] = _poly(poly)
		out.append(copy)
	return out


## Grundrisse der vom Generator gebauten Stadtgebäude (ohne Handplatziertes), einmal berechnet.
func _bestand_laden() -> Array:
	if _bestand.is_empty():
		for p: GlbPlacement in CityBuildings.plan_all(PLAN_PATH, false):
			if p.footprint.size() >= 3:
				_bestand.append(_poly(p.footprint))
				_bestand_polys.append(p.footprint)
	return _bestand


## Belegt: vom Editor übergebene Grundrisse plus der Bestand des Generators.
func _belegt(raw: Variant) -> Array[PackedVector2Array]:
	_bestand_laden()
	var out: Array[PackedVector2Array] = _parse_taken(raw)
	var removed := BuildingOverrides.load_removed(BuildingOverrides.path_for(PLAN_PATH))
	for poly: PackedVector2Array in _bestand_polys:
		if not BuildingOverrides.is_removed(poly, removed):
			out.append(poly)
	return out


## Entfernte Generator-Gebäude als [{x, z}] (Mittelpunkte).
func _entfernt() -> Array:
	var out: Array = []
	for r: Vector2 in BuildingOverrides.load_removed(BuildingOverrides.path_for(PLAN_PATH)):
		out.append({"x": _r(r.x), "z": _r(r.y)})
	return out


## Grundriss und „frei“ für ein Modell an fester Lage/Drehung (Drehen, Tauschen).
func _grundriss(req: Dictionary) -> Dictionary:
	var key := str(req.get("key", ""))
	var pos := Vector2(float(req.get("x", 0.0)), float(req.get("z", 0.0)))
	var rot := float(req.get("rot", 0.0))
	var taken: Array[PackedVector2Array] = _belegt(req.get("taken", []))
	var poly := BuildingSnap.footprint(pos, rot, _rect(key))
	return {"poly": _poly(poly), "free": BuildingSnap.is_free(poly, _bands, taken)}


func _speichern(req: Dictionary) -> Dictionary:
	var placements: Array[Dictionary] = []
	var raw: Variant = req.get("placements", [])
	if raw is Array:
		for item: Variant in raw:
			if not item is Dictionary:
				continue
			var d: Dictionary = item as Dictionary
			(
				placements
				. append(
					{
						"key": str(d.get("key", "")),
						"x": float(d.get("x", 0.0)),
						"z": float(d.get("z", 0.0)),
						"rot": float(d.get("rot", 0.0)),
					}
				)
			)
	var removed: Array[Dictionary] = []
	var rem_raw: Variant = req.get("removed", [])
	if rem_raw is Array:
		for item: Variant in rem_raw:
			if item is Dictionary:
				var d: Dictionary = item as Dictionary
				removed.append({"x": float(d.get("x", 0.0)), "z": float(d.get("z", 0.0))})
	var path := BuildingOverrides.path_for(PLAN_PATH)
	var ok := BuildingOverrides.save_entries(path, placements, removed)
	return {"ok": ok, "anzahl": placements.size()}


func _rect(key: String) -> Rect2:
	if not _rect_cache.has(key):
		_rect_cache[key] = BuildingAssets.rect(key)
	return _rect_cache[key] as Rect2


func _parse_taken(raw: Variant) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if not raw is Array:
		return out
	for poly_raw: Variant in raw:
		if not poly_raw is Array:
			continue
		var poly := PackedVector2Array()
		for pt: Variant in poly_raw:
			if pt is Array:
				var arr: Array = pt as Array
				if arr.size() >= 2:
					poly.append(Vector2(float(arr[0]), float(arr[1])))
		if poly.size() > 0:
			out.append(poly)
	return out


func _poly(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for v: Vector2 in poly:
		out.append([_r(v.x), _r(v.y)])
	return out


func _r(v: float) -> float:
	return round(v * 100.0) / 100.0
