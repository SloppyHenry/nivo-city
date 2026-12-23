class_name GreenTool
extends RefCounted
## Greenery in build mode: place single plants, fill up to the density with the brush (never
## denser). Removing: [method HouseActions.erase_green]. Density = plants per 100 m²; variety
## 0 = only the main species at equal size, 100 = all chosen species equally often, size ±35 %.
## Plants live in
## [member MapData.greenery_objects]. Street furniture snaps to the sidewalk via [StreetFurnitureSnap].
## "Bewuchs" paints forest, meadow, bushes, rock and reed by rules ([GrowthBrush]); "Fläche" fills
## a rectangle of two clicks (F: the whole map) by the same rules.

enum Mode { SINGLE, BRUSH, LINE, GROWTH, AREA }
## Growth brush and area fill offered in the bar (off until plant stacks are batched per tile).
const GROWTH_READY := true

## Size spread at variety 100.
const SCALE_SPREAD := 0.35
const MARGIN := 1.5
const LINE_GAP := 10.0

var mode := Mode.BRUSH
var density := 2.0
var variety := 50.0
var radius := 12.0
## Fixed direction of single objects in degrees (key R); NAN = random.
var turn := NAN
## Terrain for the growth rules ([GrowthBrush]); null = no growth brush.
var field: HeightField
## Chosen preset of the bar (growth mix).
var preset := "park"
## Chosen species; the first is the main species.
var species: Array[String] = []
var actions: HouseActions
var cells: HouseCells
var preview: HousePreview
var label: RoadLabel
var juice: BuildJuice
## New plants of the last stroke and duration of the last stamping in ms.
var last_added := 0
var last_ms := 0.0

var _pos := Vector2.ZERO
var _line_start: Variant = null
var _screen := Vector2.ZERO
var _down := false
## Alt held: don't snap furniture.
var _free_place := false
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 777


func set_preset(name: String) -> void:
	var p: Dictionary = GreeneryGenerator.PRESETS.get(name, {})
	species.assign((p.get("mix", {}) as Dictionary).keys())
	density = clampf(float(p.get("density", density)), 0.1, 4.0)


## Ends a running stroke (it stays one undo step) and drops an open line or area.
func cancel() -> void:
	release()
	_line_start = null
	if preview != null:
		preview.clear()
	if label != null:
		label.visible = false


## A stroke, line or area is under way.
func is_drawing() -> bool:
	return _down or _line_start != null


## Drops the open first point of a line or area; false if there is none.
func drop_line() -> bool:
	var was := _line_start != null
	_line_start = null
	return was


## Key R: single objects face the same way, 45° (fine: 15°) further each time.
func rotate_step(fine: bool = false) -> void:
	turn = 0.0 if is_nan(turn) else fposmod(turn + (15.0 if fine else 45.0), 360.0)
	_show()


func motion(world: Vector2, screen: Vector2, alt: bool = false) -> void:
	_pos = world
	_free_place = alt
	_screen = screen
	if _down and (mode == Mode.BRUSH or mode == Mode.GROWTH):
		stamp()
	_show()


func press() -> bool:
	if mode == Mode.AREA:
		return _area_click()
	if species.is_empty() and mode != Mode.GROWTH:
		return false
	if mode == Mode.SINGLE:
		var ok := actions.commit("Pflanze setzen", _place_one)
		if ok and juice != null:
			juice.pulse(_pos, NeonPalette.NEON_GREEN, 5.0)
		return ok
	if mode == Mode.LINE:
		if _line_start == null:
			_line_start = _pos
			return true
		var a: Vector2 = _line_start
		_line_start = null
		var ok := actions.commit("Grün-Reihe", func() -> void: _place_line(a, _pos))
		if ok and juice != null:
			juice.pulse(_pos, NeonPalette.NEON_GREEN, 8.0)
		return ok
	_down = true
	actions.begin_group()
	return stamp() > 0


func _place_line(a: Vector2, b: Vector2) -> void:
	var dist := a.distance_to(b)
	var step := maxf(3.0, LINE_GAP / maxf(0.5, density * 0.5))
	var count := maxi(2, roundi(dist / step) + 1)
	var saved := _pos
	for i: int in count:
		_pos = a.lerp(b, float(i) / float(count - 1))
		_place_one()
	_pos = saved


func release() -> void:
	if _down:
		_down = false
		var names := {Mode.BRUSH: "Grün malen", Mode.GROWTH: "Bewuchs malen"}
		actions.end_group(str(names.get(mode, "Grün")))


## One brush stamp at the pointer position; number of new plants.
func stamp() -> int:
	var t0 := Time.get_ticks_usec()
	var n := 0
	match mode:
		Mode.GROWTH:
			n = GrowthBrush.fill(self, _pos, radius)
		_:
			n = _fill()
	cells.flush()
	last_added = n
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return n


func _place_one() -> void:
	var s := _single_spot()
	if not s["ok"]:
		return
	var o := _object(s["pos"], true)
	if not is_nan(turn) and mode == Mode.SINGLE:
		o["rot"] = turn
	if not is_nan(float(s["rot"])):
		o["rot"] = snappedf(float(s["rot"]), 0.1)
	actions.map.greenery_objects.append(o)


## Where a single object would go: {"pos", "rot", "ok"}.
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
	blocked.append_array(MapPlaces.blocked_areas(actions.map))  # the brush keeps out of no-go areas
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


## House footprints in the surrounding area (to keep clear).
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


## New plant at [p]: species by variety, size ±[constant SCALE_SPREAD] × variety.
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
		preview.show_circle(_pos, radius)
	if label != null:
		label.show_at(_screen, _text(), true)


func _text() -> String:
	match mode:
		Mode.SINGLE:
			var name := "Einzeln" if species.is_empty() else GreeneryCatalog.label_of(species[0])
			return name if is_nan(turn) else "%s · %d°" % [name, roundi(turn)]
	return "%.1f je 100 m² · Vielfalt %d" % [density, roundi(variety)]


## "Fläche": first click sets a corner, the second fills the rectangle by the growth rules.
func _area_click() -> bool:
	if _line_start == null:
		_line_start = _pos
		return true
	var r := Rect2(_line_start as Vector2, Vector2.ZERO).expand(_pos)
	_line_start = null
	return fill_area(r) >= 0


## Fills [param r] (the whole map if empty) by the growth rules as one undo step.
func fill_area(r: Rect2 = Rect2()) -> int:
	if field == null:
		return -1
	var area := r if r.has_area() else field.area()
	var t0 := Time.get_ticks_usec()
	var n: Array[int] = [0]
	actions.commit(
		"Fläche bewachsen",
		func() -> void: n[0] = GrowthBrush.fill(self, Vector2.ZERO, 0.0, area, false)
	)
	cells.flush()
	last_added = n[0]
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return n[0]
