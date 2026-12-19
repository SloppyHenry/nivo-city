extends SceneTree
## Cost of the parked cars in the same run: draw calls and frame time with the parked city cars
## shown and hidden, four times in turn (order swapped), once every cell is built. Start like the perf driver:
##   godot --path . --script tools/dev/parken/parken_messung.gd [-- yaw:pitch:dist:tx:ty:tz]
## End: "PARKEN MESSUNG mit=<dc>/<ms> ohne=<dc>/<ms> plus=<dc>".

const SETTLE_S := 12.0
const FRAMES := 90

var _shown := true
var _prims := {true: 0.0, false: 0.0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	change_scene_to_file("res://src/world/world.tscn")
	await create_timer(SETTLE_S).timeout
	var parked: Node3D = current_scene.find_child("ParkedCars", true, false) as Node3D
	if parked == null:
		print("PARKEN MESSUNG FEHLER: keine ParkedCars")
		quit()
		return
	_pose()
	while not (parked.get(&"_todo") as Dictionary).is_empty():
		await process_frame
	await create_timer(2.0).timeout
	var sums := {true: Vector2.ZERO, false: Vector2.ZERO}
	for round: int in 4:
		for shown: bool in [true, false] if round % 2 == 0 else [false, true]:
			parked.visible = shown
			_shown = shown
			for i: int in 20:
				await process_frame
			sums[shown] += await _sample()
	var with: Vector2 = sums[true] / 4.0
	var without: Vector2 = sums[false] / 4.0
	print(
		(
			"PARKEN MESSUNG mit=%d/%.2fms ohne=%d/%.2fms plus=%d zellen=%d sichtbar=%d"
			% [
				with.x,
				with.y,
				without.x,
				without.y,
				with.x - without.x,
				parked.get_child_count(),
				_in_view(parked)
			]
		)
	)
	print("PARKEN DREIECKE plus=%d" % ((_prims[true] - _prims[false]) / 4.0))
	quit()


## Mean draw calls and frame time over [constant FRAMES] frames.
func _sample() -> Vector2:
	var calls := 0.0
	var prims := 0.0
	var t0 := Time.get_ticks_usec()
	for i: int in FRAMES:
		await process_frame
		calls += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		prims += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
	_prims[_shown] += prims / FRAMES
	return Vector2(calls / FRAMES, float(Time.get_ticks_usec() - t0) / 1000.0 / FRAMES)


## Meshes of [param parked] the camera draws now: inside its view range and frustum.
func _in_view(parked: Node3D) -> int:
	var cam := parked.get_viewport().get_camera_3d()
	var planes := cam.get_frustum()
	var count := 0
	for mi: MeshInstance3D in parked.get_children():
		var box := mi.global_transform * mi.get_aabb()
		var d := cam.global_position.distance_to(box.get_center())
		if d < mi.visibility_range_begin or d > mi.visibility_range_end:
			continue
		var inside := true
		for plane: Plane in planes:
			var corner := (
				box.position
				+ Vector3(
					box.size.x if plane.normal.x < 0.0 else 0.0,
					box.size.y if plane.normal.y < 0.0 else 0.0,
					box.size.z if plane.normal.z < 0.0 else 0.0
				)
			)
			inside = inside and not plane.is_point_over(corner)
		count += int(inside)
	return count


## Free camera pose from the arguments (as the perf driver's pose, without the name).
func _pose() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var p := arg.split(":")
		if p.size() != 6:
			continue
		var cam: Camera3D = current_scene.find_child("Camera3D", true, false) as Camera3D
		cam.set("yaw", float(p[0]))
		cam.set("pitch", float(p[1]))
		cam.set("distance", float(p[2]))
		cam.set("target", Vector3(float(p[3]), float(p[4]), float(p[5])))
		cam.set("_idle", -1000.0)
