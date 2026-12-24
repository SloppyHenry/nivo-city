extends "res://tests/test_case.gd"
## Basins of houses (`wasser_json`) are water of the game: the lookup finds them at the right
## height, a figure steps in, swims and pulls itself out over the edge, and the ground of the
## city is open over them ([HousePools]).

const KEY := "oeffentlich/testhaus"
const DT := 1.0 / 60.0

var _house: GDScript = load("res://tools/dev/innenraum/testhaus.gd")
var _body := RID()
var _shape: Shape3D
var _world: World3D


func before_each() -> void:
	WaterQuery.reset()
	_house.call(&"put")
	HousePools.add(KEY, Transform3D.IDENTITY)


func after_each() -> void:
	if _body.is_valid():
		PhysicsServer3D.free_rid(_body)
		_body = RID()
	WaterQuery.reset()
	BuildingPlaces.clear()
	HouseSeats.clear()


func test_water_is_only_in_the_basin_and_on_its_floor() -> void:
	var s := WaterQuery.at(Vector3(3.0, 0.1, 0.0))
	assert_almost_eq(s.level, 0.1, 0.001)
	assert_almost_eq(s.bed, -1.5, 0.001)
	assert_almost_eq(s.depth, 1.6, 0.001)
	assert_true(WaterQuery.at(Vector2(3.0, 0.0)).wet(), "seen from above")
	assert_false(WaterQuery.at(Vector3(3.0, 3.3, 0.0)).wet(), "the floor above is dry")
	assert_false(WaterQuery.at(Vector3(-3.0, 0.1, 0.0)).wet(), "beside it")
	var pts := PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(-5, 3.6)])
	var many := WaterQuery.at_many(pts)
	assert_true(is_nan(many[0]) and many.size() == 3 * WaterQuery.STRIDE)
	assert_almost_eq(many[WaterQuery.STRIDE], 0.1, 0.001)
	assert_almost_eq(many[2 * WaterQuery.STRIDE + 1], -0.55, 0.001, "the whirlpool")


func test_a_turned_house_turns_its_basin() -> void:
	WaterQuery.reset()
	HousePools.add(KEY, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(100.0, 2.0, 50.0)))
	var at := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(100.0, 2.0, 50.0))
	var s := WaterQuery.at(at * Vector3(5.0, 0.0, 2.0))
	assert_almost_eq(s.level, 2.1, 0.001)
	assert_false(WaterQuery.at(at * Vector3(-3.0, 0.0, 0.0)).wet())


func test_the_ground_is_open_over_the_basins() -> void:
	var big := PackedVector3Array(
		[Vector3(-50, -0.4, -50), Vector3(50, -0.4, -50), Vector3(50, -0.4, 50)]
	)
	big.append_array([Vector3(-50, -0.4, -50), Vector3(50, -0.4, 50), Vector3(-50, -0.4, 50)])
	var open := HousePools.cut(big)
	var holes := 0.0
	for p: HousePools.Pool in HousePools.list:
		holes += absf(_area(p.rim))
	var left := 0.0
	for i: int in range(0, open.size(), 3):
		var t := PackedVector2Array()
		for k: int in 3:
			t.append(Vector2(open[i + k].x, open[i + k].z))
			assert_almost_eq(open[i + k].y, -0.4, 0.0001)
		assert_true(Geometry2D.is_polygon_clockwise(t) == _clockwise(big), "same side up")
		left += absf(_area(t))
		assert_true(HousePools.at((t[0] + t[1] + t[2]) / 3.0) == null, "a rest over the water")
	assert_almost_eq(left, 10000.0 - holes, 0.5)


func test_in_by_the_steps_swim_and_out_over_the_edge() -> void:
	var space := _space()
	var swim := AvatarSwim.new()
	swim.rim = func(p: Vector3) -> Variant: return InteriorBody.floor_at(space, p, p.y)
	# Down the steps in the corner, away from the wall.
	var p := Vector3(0.3, 0.25, 4.6)
	var seen := {}
	for i: int in 200:
		p = _step(space, swim, p, Vector2(0.0, -1.0), seen)
	assert_true(seen.has(AvatarSwim.Posture.WADE), "wades on the steps: %s" % seen)
	assert_eq(swim.posture, AvatarSwim.Posture.SWIM)
	assert_almost_eq(p.y, 0.1 - AvatarSwim.FLOAT, 0.05, "floats: %s" % p)
	assert_true(p.z > -2.5 and p.z < 0.0, "swims across: %s" % p)
	# On against the opposite wall: it pulls itself up onto the floor.
	for i: int in 300:
		p = _step(space, swim, p, Vector2(0.0, -1.0), seen)
		if swim.posture == AvatarSwim.Posture.DRY and not swim.is_climbing():
			break
	assert_eq(swim.posture, AvatarSwim.Posture.DRY, "out of the water: %s" % p)
	assert_almost_eq(p.y, 0.25, 0.06, "on the floor: %s" % p)
	assert_true(p.z < -2.6, "beside the basin: %s" % p)


func _step(
	space: PhysicsDirectSpaceState3D, swim: AvatarSwim, p: Vector3, dir: Vector2, seen: Dictionary
) -> Vector3:
	var way := Vector3(dir.x, 0.0, dir.y) * swim.speed(3.0, false) * DT
	var out := swim.resolve(p, InteriorBody.move(space, p, p + way), dir, {}, DT)
	seen[swim.posture] = true
	return out


## The test house as a solid in a world of its own.
func _space() -> PhysicsDirectSpaceState3D:
	var cat := InteriorCatalog.new()
	var scene: PackedScene = _house.call(&"put", cat)
	var m := InteriorModel.from_scene(KEY, scene, cat.entry(KEY))
	_shape = m.floor_data(0, false)["formen"][0]
	_world = World3D.new()
	_body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(_body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(_body, _world.space)
	PhysicsServer3D.body_add_shape(_body, _shape.get_rid(), Transform3D.IDENTITY)
	PhysicsServer3D.body_test_motion(_body, PhysicsTestMotionParameters3D.new())
	return _world.direct_space_state


static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i: int in poly.size():
		sum += poly[i].cross(poly[(i + 1) % poly.size()])
	return sum * 0.5


static func _clockwise(tris: PackedVector3Array) -> bool:
	var t := PackedVector2Array()
	for k: int in 3:
		t.append(Vector2(tris[k].x, tris[k].z))
	return Geometry2D.is_polygon_clockwise(t)
