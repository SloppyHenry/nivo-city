class_name HouseCells
extends RefCounted
## Cell index of the city MultiMeshes in build mode: houses and small stuff (roof parts, front
## yards, plants) per 120 m cell ([constant CityBuildings.CELL]). A change only rebuilds the stacks
## of the touched cells ([method flush]).
## Islands (scene instances) stay untouched and cannot be removed.

## Zelle (Vector2i) → Array[GlbPlacement].
var _houses := {}
var _kit := {}
## Cell → Array[String]: built stacks "group/model@zx,zz" (for clearing).
var _built := {}
var _dirty := {}
var _city: CityBuildings
var _plants := PlantStacks.new()
## Houses hidden by road building no longer count (they are as good as removed).
var hider: BuildingHider
## Duration of the last [method flush] in ms.
var last_flush_ms := 0.0
## Terrain that houses and small stuff follow (null = flat, touch nothing).
var ground: GroundHeight


func setup(city: CityBuildings) -> void:
	_city = city
	_plants.setup(city)
	if city.stages != null:
		city.stages.built.connect(_near_built)
	for p: GlbPlacement in city.placements:
		_put(_houses, p)
	for p: GlbPlacement in city.kit:
		_put(_kit, p)
	for c: Vector2i in _houses.keys() + _kit.keys():
		if city.stacks_later:
			_dirty[c] = true
		else:
			_built[c] = _batches(c)
	if city.stacks_later:
		_plants.mark_all(city.kit)


## The scene node with the MultiMeshes (for a [BuildingHider] of one's own).
func city() -> CityBuildings:
	return _city


## Everything standing now (houses and small stuff), e.g. for the places people visit.
func all_placed() -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for dict: Dictionary in [_houses, _kit]:
		for list: Array[GlbPlacement] in dict.values():
			out.append_array(list)
	return out


func add_house(p: GlbPlacement) -> void:
	_lift(p, true)
	_city.placements.append(p)
	_put(_houses, p)
	_mark(p)


func add_kit(p: GlbPlacement) -> void:
	_lift(p, false)
	_city.kit.append(p)
	_put(_kit, p)
	_mark(p)


func remove_house(p: GlbPlacement) -> void:
	_city.placements.erase(p)
	_take(_houses, p)
	_mark(p)


func remove_kit(p: GlbPlacement) -> void:
	_city.kit.erase(p)
	_take(_kit, p)
	_mark(p)


## All houses (without islands) with their center in the square around [pos] with half edge [r].
func houses_near(pos: Vector2, r: float, with_islands: bool = false) -> Array[GlbPlacement]:
	return _near(_houses, pos, r, with_islands)


func kit_near(pos: Vector2, r: float) -> Array[GlbPlacement]:
	return _near(_kit, pos, r, true)


## The house (without islands) at [pos], else one reaching over it (court, cables), or null.
func house_at(pos: Vector2) -> GlbPlacement:
	var over: GlbPlacement = null
	for p: GlbPlacement in _near(_houses, pos, 40.0, false):
		for part: PackedVector2Array in p.outlines():
			if Geometry2D.is_point_in_polygon(pos, part):
				return p
		if p.footprint.size() >= 3 and Geometry2D.is_point_in_polygon(pos, p.footprint):
			over = p
	return over


## Every cell with houses.
func house_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(_houses.keys())
	return out


## The houses of cell [param c], those hidden by a new street included.
func houses_of(c: Vector2i) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	out.assign(_houses.get(c, []))
	return out


## [param p] stands as [param model] from now on (visible after the next flush).
func set_model(p: GlbPlacement, model: String) -> void:
	p.model = model
	_mark(p)


## What all houses (islands too) around [pos] have on the ground – the "taken" for snapping.
func footprints_near(pos: Vector2, r: float, but: Array = []) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: GlbPlacement in _near(_houses, pos, r, true):
		if not but.has(p):
			out.append_array(p.outlines())
	return out


## All houses of the cells that touch [box].
func houses_in_box(box: Rect2) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in _near(
		_houses, box.get_center(), maxf(box.size.x, box.size.y) * 0.5 + 30.0, true
	):
		if box.has_point(Vector2(p.transform.origin.x, p.transform.origin.z)):
			out.append(p)
	return out


## Puts houses and small stuff in square [box] onto the terrain (cells are marked for rebuild).
func lift_area(box: Rect2) -> int:
	var n := 0
	var r := maxf(box.size.x, box.size.y) * 0.5 + 40.0
	for house: bool in [true, false]:
		var list := (
			houses_near(box.get_center(), r, true) if house else kit_near(box.get_center(), r)
		)
		for p: GlbPlacement in list:
			if box.has_point(Vector2(p.transform.origin.x, p.transform.origin.z)):
				if _lift(p, house):
					_mark(p)
					n += 1
	return n


## Moves [p] to the terrain height (difference to the last set height); what stands on a street
## with stored heights is there already.
func _lift(p: GlbPlacement, house: bool) -> bool:
	if ground == null or p.group == IslandPlanner.GROUP or p.on_profile:
		return false
	var o := Vector2(p.transform.origin.x, p.transform.origin.z)
	var foot := p.footprint if house else PackedVector2Array()
	var drawn := NAN if house else DrawnGround.height_at(o.x, o.y)
	var y := ParkingGround.of_building(p.group, ground, o, foot) if is_nan(drawn) else drawn
	var old: float = p.get_meta(&"ty", 0.0)
	if is_equal_approx(old, y):
		return false
	p.transform.origin.y += y - old
	p.set_meta(&"ty", y)
	return true


## Rebuilds one changed cell or plant tile; false if nothing is left.
func flush_next() -> bool:
	if not _dirty.is_empty():
		var c: Vector2i = _dirty.keys()[0]
		_dirty.erase(c)
		_rebuild_cell(c)
		return true
	return _plants.flush_next(_kit)


## Rebuilds all changed cells and returns them. Duration in [member last_flush_ms].
func flush() -> Array[Vector2i]:
	var t0 := Time.get_ticks_usec()
	var done: Array[Vector2i] = []
	for c: Vector2i in _dirty:
		_rebuild_cell(c)
		done.append(c)
	_dirty.clear()
	_plants.flush(_kit)
	last_flush_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return done


static func cell_of(p: GlbPlacement) -> Vector2i:
	return Vector2i(
		floori(p.transform.origin.x / CityBuildings.CELL),
		floori(p.transform.origin.z / CityBuildings.CELL)
	)


## Name of the stack in the scene (like [CityBuildings] and [BuildingHider]).
static func label_of(batch: String) -> String:
	return BuildingBatch.label_of(batch)


func _put(dict: Dictionary, p: GlbPlacement) -> void:
	var c := cell_of(p)
	if not dict.has(c):
		dict[c] = [] as Array[GlbPlacement]
	(dict[c] as Array[GlbPlacement]).append(p)


func _take(dict: Dictionary, p: GlbPlacement) -> void:
	var c := cell_of(p)
	if dict.has(c):
		(dict[c] as Array[GlbPlacement]).erase(p)


func _mark(p: GlbPlacement) -> void:
	if PlantStacks.is_plant(p):
		_plants.mark(p)
		return
	_dirty[cell_of(p)] = true


func _gone(p: GlbPlacement) -> bool:
	return hider != null and hider.is_hidden(p)


func _near(dict: Dictionary, pos: Vector2, r: float, with_islands: bool) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var lo := Vector2i(
		floori((pos.x - r) / CityBuildings.CELL), floori((pos.y - r) / CityBuildings.CELL)
	)
	var hi := Vector2i(
		floori((pos.x + r) / CityBuildings.CELL), floori((pos.y + r) / CityBuildings.CELL)
	)
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			for p: GlbPlacement in dict.get(Vector2i(x, z), []):
				if (with_islands or p.group != IslandPlanner.GROUP) and not _gone(p):
					out.append(p)
	return out


## Stack names of cell [c] from the lists (without islands).
func _batches(c: Vector2i) -> Array[String]:
	var out: Array[String] = []
	for dict: Dictionary in [_houses, _kit]:
		for p: GlbPlacement in dict.get(c, []):
			if p.group == IslandPlanner.GROUP or PlantStacks.is_plant(p):
				continue
			var b := "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]
			if not out.has(b):
				out.append(b)
	return out


## A hidden house stays hidden in the near stage of [param batch] built later.
func _near_built(batch: String) -> void:
	if hider == null:
		return
	for p: GlbPlacement in hider.hidden_list():
		if BuildingBatch.batch_key(p, CityBuildings.CELL) == batch:
			hider.extend(p)


func _rebuild_cell(c: Vector2i) -> void:
	for b: String in _built.get(c, [] as Array[String]):
		var label := label_of(b)
		if _city.stages != null:
			_city.stages.forget(b)
		if _city.clips != null:
			_city.clips.take(b)
		for n: String in BuildingBatch.names(label):
			var node := _city.get_node_or_null(n)
			if node != null:
				_city.remove_child(node)
				node.free()
	var groups := {}
	for dict: Dictionary in [_houses, _kit]:
		for p: GlbPlacement in dict.get(c, []):
			if p.group == IslandPlanner.GROUP or PlantStacks.is_plant(p):
				continue
			var b := "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]
			if not groups.has(b):
				groups[b] = [] as Array[Transform3D]
			(groups[b] as Array[Transform3D]).append(p.transform)
	for b: String in groups:
		_city.add_batch(b, groups[b], false)
		_city.add_batch(b, groups[b], true)
		var mid := _city.get_node_or_null(label_of(b) + CityBuildings.FERN) as GeometryInstance3D
		if mid != null:
			FarStage.adopt(mid)
	_built[c] = _batches(c)
	if hider != null:
		for p: GlbPlacement in hider.hidden_list():
			if cell_of(p) == c:
				hider.rebind(p)
