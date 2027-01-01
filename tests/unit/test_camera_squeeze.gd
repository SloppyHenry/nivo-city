extends "res://tests/test_case.gd"
## No room behind the figure and none above: the camera moves out beside the shoulder, and a
## figure it cannot keep away from is drawn half transparent.

const PIVOT := Vector3(0.0, OrbitCamera.PIVOT_HEIGHT, 0.0)


## A clip like the rooms': nothing gets out of [param box].
func _inside(box: AABB) -> Callable:
	return func(from: Vector3, at: Vector3) -> Vector3:
		if box.has_point(at) or not box.grow(0.001).has_point(from):
			return at
		var t := 1.0
		for axis: int in 3:
			var way := at[axis] - from[axis]
			var wall := box.position[axis] if way < 0.0 else box.end[axis]
			if absf(way) > 1e-6:
				t = minf(t, (wall - from[axis]) / way)
		return from.lerp(at, maxf(t, 0.0))


func _camera(clip: Callable, frames: int) -> OrbitCamera:
	var cam := OrbitCamera.new()
	cam.enclosed = true
	cam.yaw = 0.0
	cam.pitch = 0.0
	var step := 0.0 if frames == 0 else 1.0 / 60.0
	for i: int in maxi(frames, 1):
		var before := cam.position
		cam.follow(PIVOT, [], step, clip)
		if i > 0:
			assert_true(cam.position.distance_to(before) < 0.2, "no hop at frame %d" % i)
	return cam


## A wall 0.35 m behind, the ceiling just above the head (the platform end of a station).
func test_wall_and_low_ceiling_go_beside_the_shoulder() -> void:
	var box := AABB(Vector3(-3.0, 0.0, -0.35), Vector3(6.0, 1.7, 4.0))
	for frames: int in [0, 120]:
		var cam := _camera(_inside(box), frames)
		assert_true(box.grow(0.01).has_point(cam.position), "inside the room")
		assert_true(absf(cam.position.x) > 0.6, "beside, at %s" % cam.position)
		assert_false(cam.crowds_figure(PIVOT), "figure clear")
		cam.free()


## A wall behind in a room with a high ceiling: not down onto the top of the head.
func test_wall_in_a_high_room_goes_beside_the_shoulder() -> void:
	var box := AABB(Vector3(-3.0, 0.0, -0.35), Vector3(6.0, 4.0, 4.0))
	var cam := _camera(_inside(box), 120)
	assert_true(absf(cam.position.x) > 0.6, "beside, at %s" % cam.position)
	assert_false(cam.crowds_figure(PIVOT), "figure clear")
	cam.free()


## In a corner it takes the side without the second wall (the right one is -x here).
func test_a_corner_takes_the_free_side() -> void:
	var box := AABB(Vector3(-0.35, 0.0, -0.35), Vector3(4.0, 1.7, 4.0))
	var cam := _camera(_inside(box), 120)
	assert_true(cam.position.x > 0.6, "free side, at %s" % cam.position)
	var side := signf(cam.position.x)
	for i: int in 60:
		cam.follow(PIVOT, [], 1.0 / 60.0, _inside(box))
		assert_eq(signf(cam.position.x), side, "stays on its side")
	cam.free()


func test_no_room_anywhere_fades_the_figure_instead_of_hiding_it() -> void:
	var box := AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.7, 4.0))
	var cam := _camera(_inside(box), 0)
	assert_true(cam.crowds_figure(PIVOT), "close to the figure")
	assert_false(cam.first_person, "no first person by itself")
	var figure := Node3D.new()
	var part := MeshInstance3D.new()
	figure.add_child(part)
	CameraSqueeze.fade(figure, true)
	assert_almost_eq(part.transparency, CameraSqueeze.FADE, 0.01, "half transparent")
	CameraSqueeze.fade(figure, false)
	assert_eq(part.transparency, 0.0, "solid again")
	figure.free()
	cam.free()
