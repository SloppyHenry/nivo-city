class_name GreenTool
extends RefCounted
## Grün im Bau-Modus: Einzeln setzen, mit dem Pinsel bis zur Dichte auffüllen (nie dichter),
## entfernen. Dichte = Pflanzen je 100 m²; Vielfalt 0 = nur die Hauptart in gleicher Größe,
## 100 = alle gewählten Arten gleich oft, Größe ±35 %. Pflanzen liegen in
## [member MapData.greenery_objects]. Straßenmöbel rasten über [StreetFurnitureSnap] am Gehweg ein.

enum Mode { SINGLE, BRUSH, ERASE }

## Größenstreuung bei Vielfalt 100.
const SCALE_SPREAD := 0.35
const MARGIN := 1.5

var mode := Mode.BRUSH
var density := 2.0
var variety := 50.0
var radius := 12.0
## Gewählte Arten; die erste ist die Hauptart.
var species: Array[String] = []
var actions: HouseActions
var cells: HouseCells
var preview: HousePreview
var label: RoadLabel
## Neue Pflanzen des letzten Strichs und Dauer der letzten Stempelung in ms.
var last_added := 0
var last_ms := 0.0

var _pos := Vector2.ZERO
var _screen := Vector2.ZERO
var _down := false
## Alt gehalten: Möbel nicht einrasten.
var _free_place := false
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 777


func set_preset(name: String) -> void:
	var p: Dictionary = GreeneryGenerator.PRESETS.get(name, {})
	species.assign((p.get("mix", {}) as Dictionary).keys())
	density = clampf(float(p.get("density", density)), 0.1, 4.0)


func cancel() -> void:
	_down = false
	if preview != null:
		preview.clear()
	if label != null:
		label.visible = false


func motion(world: Vector2, screen: Vector2, alt: bool = false) -> void:
	_pos = world
	_free_place = alt
	_screen = screen
	if _down and mode != Mode.SINGLE:
		stamp()
	_show()


func press() -> bool:
	if species.is_empty():
		return false
	if mode == Mode.SINGLE:
		return actions.commit("Pflanze setzen", _place_one)
	_down = true
	actions.begin_group()
	return stamp() > 0


func release() -> void:
	if _down:
		_down = false
		actions.end_group("Grün malen" if mode == Mode.BRUSH else "Grün entfernen")


## Ein Pinselabdruck an der Zeigerposition; Zahl der neuen (oder entfernten) Pflanzen.
func stamp() -> int:
	var t0 := Time.get_ticks_usec()
	var n := _erase() if mode == Mode.ERASE else _fill()
	cells.flush()
	last_added = n
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return n


func _place_one() -> void:
	var s := _single_spot()
	if not s["ok"]:
		return
	var o := _object(s["pos"], true)
	if not is_nan(float(s["rot"])):
		o["rot"] = snappedf(float(s["rot"]), 0.1)
	actions.map.greenery_objects.append(o)


## Wohin ein einzelnes Objekt käme: {"pos", "rot", "ok"}.
func _single_spot() -> Dictionary:
	var bands := actions.bands_near(_pos, 40.0)
	var blocked := _blocked(_pos, 6.0)
	if not species.is_empty() and StreetFurnitureSnap.applies(species[0]):
		var s := StreetFurnitureSnap.place(species[0], _pos, bands, _free_place)
		s["ok"] = s["ok"] and _outside(s["pos"], blocked)
		return s
	return {"pos": _pos, "rot": NAN, "ok": _free(_pos, blocked, bands)}


func _fill() -> int:
	var near := cells.kit_near(_pos, radius + 6.0)
	var have: Array[Vector2] = []
	for p: GlbPlacement in near:
		if p.area_name == "GREENERY":
			have.append(Vector2(p.transform.origin.x, p.transform.origin.z))
	var inside := 0
	for v: Vector2 in have:
		if v.distance_to(_pos) <= radius:
			inside += 1
	var need := int(density * PI * radius * radius / 100.0) - inside
	if need <= 0:
		return 0
	var gap := maxf(1.2, sqrt(100.0 / density) * 0.6)
	var blocked := _blocked(_pos, radius)
	var bands := actions.bands_near(_pos, radius + 30.0)
	var added := 0
	for i: int in need * 6:
		var c := _pos + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf())
		if not _free(c, blocked, bands) or _too_close(c, have, gap):
			continue
		var o := _object(c, false)
		actions.map.greenery_objects.append(o)
		actions.sync.add_green(o)
		have.append(c)
		added += 1
		if added >= need:
			break
	return added


func _erase() -> int:
	var gone := 0
	var list := actions.map.greenery_objects
	for p: GlbPlacement in cells.kit_near(_pos, radius + 2.0):
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		if p.area_name != "GREENERY" or o.distance_to(_pos) > radius:
			continue
		var sig := HouseSync.green_sig_of(p)
		for i: int in list.size():
			if HouseSync.green_sig(list[i]) == sig:
				list.remove_at(i)
				break
		actions.sync.remove_green(sig)
		gone += 1
	return gone


## Hausgrundrisse im Umkreis (zum Freihalten).
func _blocked(c: Vector2, r: float) -> Array[PackedVector2Array]:
	return cells.footprints_near(c, r + 30.0)


func _free(p: Vector2, blocked: Array[PackedVector2Array], bands: Array[BuildingSnap.Band]) -> bool:
	if not bands.is_empty():
		var n := BuildingSnap.nearest(p, bands)
		if float(n["dist"]) - bands[int(n["index"])].half < MARGIN:
			return false
	return _outside(p, blocked)


static func _outside(p: Vector2, blocked: Array[PackedVector2Array]) -> bool:
	for poly: PackedVector2Array in blocked:
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	return true


static func _too_close(p: Vector2, have: Array[Vector2], gap: float) -> bool:
	for v: Vector2 in have:
		if v.distance_squared_to(p) < gap * gap:
			return true
	return false


## Neue Pflanze bei [p]: Art nach Vielfalt, Größe ±[constant SCALE_SPREAD] × Vielfalt.
func _object(p: Vector2, single: bool) -> Dictionary:
	var v := 0.0 if single else variety / 100.0
	var key := species[0]
	if _rng.randf() < v:
		key = species[_rng.randi() % species.size()]
	var s := 1.0 + _rng.randf_range(-SCALE_SPREAD, SCALE_SPREAD) * v
	return {
		"key": key,
		"x": snappedf(p.x, 0.01),
		"z": snappedf(p.y, 0.01),
		"rot": snappedf(_rng.randf() * 360.0, 0.1),
		"scale": snappedf(s, 0.001),
	}


func _show() -> void:
	if mode == Mode.SINGLE:
		preview.hide_ghost()
		var s := _single_spot()
		preview.show_circle(s["pos"], 1.5, s["ok"])
	else:
		preview.show_circle(_pos, radius, mode == Mode.BRUSH)
	if label != null:
		label.show_at(_screen, _text(), true)


func _text() -> String:
	match mode:
		Mode.SINGLE:
			return "Einzeln" if species.is_empty() else GreeneryCatalog.label_of(species[0])
		Mode.ERASE:
			return "Entfernen"
	return "%.1f je 100 m² · Vielfalt %d" % [density, roundi(variety)]
