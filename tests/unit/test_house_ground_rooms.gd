extends "res://tests/test_case.gd"
## Houses on a slope: the drawn terrain stays out of the rooms on their ground floor
## ([HouseGroundRooms]), everywhere else it keeps its place and its height.

const HOUSE := "haus_hoch"
const GROUP := "altstadt"
const RISE := 0.1


func test_every_open_house_has_its_ground_floor() -> void:
	for key: String in HouseDoors.open_models():
		var all := HouseGroundRooms.rooms_of(key)
		assert_true(all.size() >= 5 and all.size() % 5 == 0, key)
		for i: int in range(0, all.size(), 5):
			assert_true(
				all[i] < all[i + 2] and all[i + 1] < all[i + 3], "a room has a size: " + key
			)


func test_the_slope_ends_at_the_walls() -> void:
	var cells := _cells_with(_house(Vector3(0.0, 0.0, 0.0)))
	var rooms := HouseGroundRooms.new()
	rooms.watch(cells)
	var list := rooms.in_box(Rect2(-40.0, -40.0, 80.0, 80.0))
	assert_true((list[1] as PackedFloat32Array).size() > 0)
	var cut := HouseGroundRooms.cut(_slope(), list)
	var all := HouseGroundRooms.rooms_of(GROUP + "/" + HOUSE)
	for i: int in range(0, all.size(), 5):
		var mid := Vector2((all[i] + all[i + 2]) * 0.5, (all[i + 1] + all[i + 3]) * 0.5)
		if mid.x * RISE > all[i + 4]:
			assert_true(is_nan(_ground_at(cut, mid)), "no ground in the room at %s" % mid)
	for at: Vector2 in [Vector2(20.0, 0.0), Vector2(-20.0, 5.0), Vector2(0.0, 25.0)]:
		assert_almost_eq(_ground_at(cut, at), at.x * RISE, 0.001, "outside at %s" % at)


func test_ground_below_the_floor_stays() -> void:
	var rooms := HouseGroundRooms.new()
	rooms.watch(_cells_with(_house(Vector3(0.0, 30.0, 0.0))))
	var ground := _slope()
	var size := (ground[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	var cut := HouseGroundRooms.cut(ground, rooms.in_box(Rect2(-40.0, -40.0, 80.0, 80.0)))
	assert_eq((cut[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), size)


func test_a_changed_house_asks_for_its_tiles() -> void:
	var cells := HouseCells.new()
	var rooms := HouseGroundRooms.new()
	rooms.watch(cells)
	assert_true(rooms.is_settled())
	var field := HeightField.create(Rect2(-600.0, -600.0, 1200.0, 1200.0))
	cells.house_changed.emit(_house(Vector3(10.0, 0.0, 10.0)))
	assert_false(rooms.is_settled())
	assert_true(rooms.outdated(field).size() > 0)
	assert_true(rooms.is_settled(), "asked once")


static func _house(at: Vector3) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = GROUP
	p.model = HOUSE
	p.transform = Transform3D(Basis.IDENTITY, at)
	var rect := BuildingAssets.rect(GROUP + "/" + HOUSE)
	p.footprint = BuildingOverrides.footprint_of(p.transform, rect)
	return p


static func _cells_with(p: GlbPlacement) -> HouseCells:
	var cells := HouseCells.new()
	cells._put(cells._houses, p)
	return cells


## Ground of 80 × 80 m in squares of 4 m that rises in x.
static func _slope() -> Array:
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for k: int in 21:
		for i: int in 21:
			var x := i * 4.0 - 40.0
			points.append(Vector3(x, x * RISE, k * 4.0 - 40.0))
			if i < 20 and k < 20:
				var a := k * 21 + i
				index.append_array([a, a + 1, a + 21, a + 1, a + 22, a + 21])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_INDEX] = index
	return out


## Height of the ground [param arrays] at [param at], NAN in an opening.
static func _ground_at(arrays: Array, at: Vector2) -> float:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var from := Vector3(at.x, 100.0, at.y)
	for t: int in range(0, index.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(
			from,
			from + Vector3.DOWN * 200.0,
			points[index[t]],
			points[index[t + 1]],
			points[index[t + 2]]
		)
		if hit is Vector3:
			return (hit as Vector3).y
	return NAN
