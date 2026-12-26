class_name PlantStacks
extends RefCounted
## Plant stacks of the build mode: one MultiMesh per plant tile and model
## ([constant BuildingBatch.PLANT_TILE]), rebuilt per tile after a change. The plants themselves
## stay in the 120 m cells of [HouseCells]; a tile covers whole cells.

## Plant tile → Array[String]: built stacks "group/model@tx,tz".
var _built := {}
var _dirty := {}
var _city: CityBuildings


func setup(city: CityBuildings) -> void:
	_city = city
	for p: GlbPlacement in city.kit:
		if BuildingBatch.is_plant(p.group + "/"):
			var t := BuildingBatch.plant_tile(p.transform.origin)
			var b := BuildingBatch.batch_key(p, CityBuildings.CELL)
			if not _built.has(t):
				_built[t] = [] as Array[String]
			if not (_built[t] as Array[String]).has(b):
				(_built[t] as Array[String]).append(b)


static func is_plant(p: GlbPlacement) -> bool:
	return BuildingBatch.is_plant(p.group + "/")


func mark(p: GlbPlacement) -> void:
	_dirty[BuildingBatch.plant_tile(p.transform.origin)] = true


func mark_all(kit: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in kit:
		if is_plant(p):
			mark(p)


## Rebuilds one changed tile; false if nothing is left.
func flush_next(kit: Dictionary) -> bool:
	if _dirty.is_empty():
		return false
	var t: Vector2i = _dirty.keys()[0]
	_dirty.erase(t)
	_rebuild(t, kit)
	return true


## Rebuilds the changed tiles from the plants in [param kit] (cell → placements).
func flush(kit: Dictionary) -> void:
	for t: Vector2i in _dirty:
		_rebuild(t, kit)
	_dirty.clear()


func _rebuild(t: Vector2i, kit: Dictionary) -> void:
	for b: String in _built.get(t, [] as Array[String]):
		for n: String in [HouseCells.label_of(b), HouseCells.label_of(b) + BuildingBatch.FERN]:
			var node := _city.get_node_or_null(n)
			if node != null:
				_city.remove_child(node)
				node.free()
	var groups := {}
	var per := int(BuildingBatch.PLANT_TILE / CityBuildings.CELL)
	for cx: int in range(t.x * per, t.x * per + per):
		for cz: int in range(t.y * per, t.y * per + per):
			for p: GlbPlacement in kit.get(Vector2i(cx, cz), []):
				if not is_plant(p):
					continue
				var b := BuildingBatch.batch_key(p, CityBuildings.CELL)
				if not groups.has(b):
					groups[b] = [] as Array[Transform3D]
				(groups[b] as Array[Transform3D]).append(p.transform)
	var built: Array[String] = []
	for b: String in groups:
		_city.add_batch(b, groups[b], false)
		built.append(b)
	_built[t] = built
