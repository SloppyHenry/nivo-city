extends "res://tests/test_case.gd"
## The drawn terrain stays below all streets ([StreetBed]), also after they changed.

var _f: HeightField
var _store: RoadStore
var _bed: StreetBed


func before_each() -> void:
	_f = HeightField.create(Rect2(-128.0, -128.0, 512.0, 512.0))
	for i: int in _f.heights.size():
		_f.heights[i] = 10.0 + 0.5 * sin(i * 0.8) + 0.05 * (i % _f.cols)
	_store = RoadStore.new()
	_bed = StreetBed.new()
	_bed.store = _store
	_street(0.0)


func after_each() -> void:
	_store.free()


## A street across tile 0 that follows the hill roughly, [param down] m lower than usual.
func _street(down: float) -> void:
	var surf := StreetMesher.Surface.new()
	var y := func(z: float) -> float: return 10.6 + 0.2 * sin(z * 0.1) - down
	for i: int in 50:
		var z := -100.0 + i * 4.0
		var a := Vector3(-20.0, y.call(z), z)
		var b := Vector3(-9.0, y.call(z), z)
		var next := Vector3(0.0, float(y.call(z + 4.0)) - float(y.call(z)), 4.0)
		surf.add_quad(a, b, b + next, a + next)
	_store.cells = {}
	for c: Vector2i in SurfaceCells.split(surf, RoadStore.CELL):
		_store.cells[c] = {"Asphalt": SurfaceCells.split(surf, RoadStore.CELL)[c]}
		_store.tile_stamps[RoadStore.tile_of_cell(c)] = _store.stamp + 1
	_store.stamp += 1


func _lower() -> PackedVector3Array:
	var arrays := TerrainTileMesher.build(_f, Vector2i.ZERO, 2, _f)
	return _bed.lower(_f, Vector2i.ZERO, arrays)


func test_terrain_does_not_lie_on_the_street() -> void:
	var verts := _lower()
	var before := _bed.above(Vector2i.ZERO, 0.0, false)
	assert_true(before[1] > 20.0, "the hill covers %.0f m² without the bed" % before[1])
	var after := _bed.above(Vector2i.ZERO, 0.001 - StreetBed.CLEAR)
	assert_true(after[0] > 1000.0, "street looked at: %.0f m²" % after[0])
	assert_eq(after[1], 0.0, "terrain on the street, up to %.2f m" % after[4])
	assert_true(verts.size() > 0)


func test_far_from_the_street_the_terrain_stays() -> void:
	var raw: PackedVector3Array = TerrainTileMesher.build(_f, Vector2i.ZERO, 2, _f)[0]
	var verts := _lower()
	for i: int in raw.size():
		if raw[i].x > 0.0:
			assert_eq(verts[i], raw[i])


func test_a_changed_street_asks_for_its_tile_again() -> void:
	_lower()
	_bed.outdated(INF)
	assert_true(_bed.outdated(INF).is_empty(), "nothing changed")
	_street(0.3)
	assert_eq(_bed.outdated(INF), [Vector2i.ZERO])
	_lower()
	assert_eq(_bed.above(Vector2i.ZERO, 0.001 - StreetBed.CLEAR)[1], 0.0)
