extends "res://tests/test_case.gd"
## Indoor movement: glides along walls and door edges, never through them, climbs steps up to
## half a metre and nothing else. Built from meshes like the real rooms.

const PACES: Array[float] = [0.03, 0.083, 0.5]

var _body := RID()
var _shapes: Array[Shape3D] = []


func test_wall_holds_at_every_pace() -> void:
	var w := _world()
	_mesh_box(Vector3(-3, 0, -1.2), Vector3(3, 2.5, -1))
	var space := _space(w)
	for pace: float in PACES:
		var p := _walk(space, Vector3.ZERO, Vector3(0, 0, -1), pace, 6.0)
		assert_true(p.z > -0.71 and p.z < -0.68, "holds in front of the wall: %s" % p)
		p = _walk(space, p, Vector3(0, 0, -1), pace, 6.0)
		assert_true(p.z > -0.71, "and stays there: %s" % p)
		p = _walk(space, Vector3.ZERO, Vector3(1, 0, -1).normalized(), pace, 2.5)
		assert_true(p.x > 1.6 and p.z > -0.71, "glides along: %s" % p)
	PhysicsServer3D.free_rid(_body)


func test_corner_stops_without_shaking() -> void:
	var w := _world()
	_mesh_box(Vector3(-3, 0, -1.2), Vector3(3, 2.5, -1))
	_mesh_box(Vector3(1, 0, -1), Vector3(1.2, 2.5, 3))
	var space := _space(w)
	var dir := Vector3(1, 0, -0.7).normalized()
	var p := _walk(space, Vector3.ZERO, dir, 0.05, 5.0)
	var q := _walk(space, p, dir, 0.05, 1.0)
	assert_true(p.x < 0.71 and p.z > -0.71 and p.distance_to(q) < 0.01, "%s %s" % [p, q])
	PhysicsServer3D.free_rid(_body)


func test_stairs_up_and_down() -> void:
	# Riser and tread as in the building models; the last one has a riser of half a metre.
	for kind: Vector2 in [Vector2(0.25, 0.25), Vector2(0.25, 0.5), Vector2(0.5, 0.5)]:
		var w := _world()
		for i: int in 6:
			var z := -1.0 - i * kind.y
			_mesh_box(Vector3(-1, 0, -6), Vector3(1, (i + 1) * kind.x, z))
		var space := _space(w)
		var top := kind.x * 6.0
		for pace: float in PACES:
			var p := _walk(space, Vector3.ZERO, Vector3(0, 0, -1), pace, 5.0)
			assert_almost_eq(p.y, top, 0.01, "up %s pace %.2f: %s" % [kind, pace, p])
			p = _walk(space, p, Vector3(0, 0, 1), pace, 5.0)
			assert_true(absf(p.y) < 0.01 and p.z > -0.5, "down %s pace %.2f: %s" % [kind, pace, p])
		PhysicsServer3D.free_rid(_body)


func test_steep_bevel_of_a_step_does_not_stop() -> void:
	# As in the building models: the last 9 cm of the riser lean back, too steep to stand on.
	for pace: float in [0.03, 0.09, 0.18]:
		for off: int in 6:
			var w := _world()
			_mesh_box(Vector3(-1, 0, -3), Vector3(1, 0.5, -1.04))
			_ramp(Vector3(-1, 0.41, -1), Vector3(1, 0.5, -1.04))
			var space := _space(w)
			var p := _walk(space, Vector3(0, 0, off * 0.007), Vector3(0, 0, -1), pace, 2.2)
			assert_almost_eq(p.y, 0.5, 0.01, "pace %.2f from %d: %s" % [pace, off, p])
			PhysicsServer3D.free_rid(_body)


func test_thin_ceiling_does_not_lift_the_figure() -> void:
	# Many floors have a top but no underside.
	var w := _world()
	_ramp(Vector3(-2, 0.9, 2), Vector3(2, 0.9, -2))
	var space := _space(w)
	assert_almost_eq(InteriorBody.move(space, Vector3.ZERO, Vector3(0.03, 0, 0)).y, 0.0, 0.001)
	PhysicsServer3D.free_rid(_body)


func test_furniture_tables_and_rails_are_no_steps() -> void:
	var things := {
		"low wall": [Vector3(-1, 0, -1.1), Vector3(1, 0.45, -1)],
		"table edge": [Vector3(-1, 0.65, -2), Vector3(1, 0.7, -1)],
		"parapet": [Vector3(-1, 0, -2), Vector3(1, 0.75, -1)],
		"rail": [Vector3(-1, 0.4, -1.05), Vector3(1, 0.45, -1)],
	}
	for thing: String in things:
		var w := _world()
		_mesh_box(things[thing][0], things[thing][1])
		var space := _space(w)
		for pace: float in PACES:
			var p := _walk(space, Vector3.ZERO, Vector3(0, 0, -1), pace, 3.0)
			assert_true(p.y < 0.01 and p.z > -0.75, "%s: %s" % [thing, p])
		PhysicsServer3D.free_rid(_body)
	var w := _world()
	var bed := StaticBody3D.new()
	InteriorFurniture.add_shapes(
		[{"pos": Vector2(0, -2), "size": Vector2(2, 2), "height": 0.2}], bed
	)
	var part := bed.get_child(0) as CollisionShape3D
	_add(part.shape, part.position)
	var space := _space(w)
	var p := _walk(space, Vector3.ZERO, Vector3(0, 0, -1), 0.05, 3.0)
	assert_true(p.y < 0.01 and p.z > -0.75, "bed: %s" % p)
	bed.free()
	PhysicsServer3D.free_rid(_body)


func test_enclosed_figure_gets_out_but_not_through() -> void:
	# A box put on the figure: it touches the wall already and may only leave the free way.
	var w := _world()
	_mesh_box(Vector3(-3, 0, -0.4), Vector3(3, 2.5, -0.2))
	var space := _space(w)
	var p := _walk(space, Vector3.ZERO, Vector3(0, 0, -1), 0.05, 2.0)
	assert_true(p.z > -0.2, "not through: %s" % p)
	p = _walk(space, p, Vector3(0, 0, 1), 0.05, 2.0)
	assert_true(p.z > 1.5, "out again: %s" % p)
	PhysicsServer3D.free_rid(_body)


func test_stair_ease_follows_and_settles() -> void:
	var e := StairEase.new()
	e.step(Vector3(0.03, 0.25, 0), 1.0 / 60.0)
	assert_almost_eq(e.offset, -0.22, 0.001, "the body still stands lower")
	for i: int in 60:
		e.step(Vector3(0.03, 0, 0), 1.0 / 60.0)
	assert_eq(e.offset, 0.0)
	e.step(Vector3(0.03, 0.02, 0), 1.0 / 60.0)
	assert_eq(e.offset, 0.0, "a ramp is shown as it is")
	e.step(Vector3(0, -3.0, 0), 1.0 / 60.0)
	assert_eq(e.offset, 0.0, "a jump to another floor as well")


func _walk(
	space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, pace: float, length: float
) -> Vector3:
	var p := from
	for i: int in ceili(length / pace):
		p = InteriorBody.move(space, p, p + dir * pace)
	return p


## A world of its own with one static body, without nodes: the tests run within one frame.
func _world() -> World3D:
	var w := World3D.new()
	_body = PhysicsServer3D.body_create()
	_shapes.clear()
	PhysicsServer3D.body_set_mode(_body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(_body, w.space)
	_mesh_box(Vector3(-8, -0.2, -8), Vector3(8, 0, 8))
	return w


## A motion test makes the physics server take over the new shapes at once.
func _space(w: World3D) -> PhysicsDirectSpaceState3D:
	PhysicsServer3D.body_test_motion(_body, PhysicsTestMotionParameters3D.new())
	return w.direct_space_state


func _mesh_box(lo: Vector3, hi: Vector3) -> void:
	_add(InteriorCollision.shape(InteriorBoxes.faces(lo, hi)), Vector3.ZERO)


## One surface from the edge at [param lo] up to the edge at [param hi].
func _ramp(lo: Vector3, hi: Vector3) -> void:
	var a := Vector3(hi.x, lo.y, lo.z)
	var b := Vector3(lo.x, hi.y, hi.z)
	_add(InteriorCollision.shape(PackedVector3Array([lo, b, hi, lo, hi, a])), Vector3.ZERO)


func _add(shape: Shape3D, at: Vector3) -> void:
	_shapes.append(shape)
	PhysicsServer3D.body_add_shape(_body, shape.get_rid(), Transform3D(Basis(), at))


func test_stair_ease_rests_in_the_water() -> void:
	var e := StairEase.new()
	e.step(Vector3(0.05, 0.25, 0.0), 1.0 / 60.0)
	assert_true(e.offset < -0.1, "lags behind on a step")
	e.step(Vector3(0.05, -0.2, 0.0), 1.0 / 60.0, true)
	assert_eq(e.offset, 0.0, "diving is shown as it is")
	assert_true(e.moved, "the body is put back once")
