extends "res://tools/dev/spieler/kollision_lauf_basis.gd"
## Sequence for [code]kollision_lauf.gd[/code]: real figure and car, real input actions.


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("KOLLISION ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(3.0)
	print("  %d feste Teile" % _life.solids.count())
	var own := _drive.own
	var car := Vector2(own.position.x, own.position.z)
	await _walk("1_laufen_auto", car, own.position.y, 0.6)
	var lamp := _open_spot(_edge_lamps())
	var tree := _open_spot(_trees())
	print("  Laterne %s, %.0f m neben der Viertelmitte" % [lamp, _middle_of(lamp)])
	await _walk("2_laufen_laterne", Vector2(lamp.x, lamp.z), lamp.y, 0.25)
	await _walk("3_laufen_baum", Vector2(tree.x, tree.z), tree.y, 0.25)
	await _crash("4_fahren_laterne", lamp)
	await _crash("5_fahren_baum", tree)
	await _out_at_wall()
	print("KOLLISION ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## Lamps far from the middle of their batch: there the pole once faded out in front of the player.
func _edge_lamps() -> Array[Vector3]:
	return SolidWorld.poles(_life.lamps.layout).filter(
		func(p: Vector3) -> bool: return _middle_of(p) > 85.0
	)


## Distance (m) from [param p] to the middle of the batch that draws the pole there.
func _middle_of(p: Vector3) -> float:
	for m: MultiMeshInstance3D in _life.lamps.find_children(
		"Quarter*", "MultiMeshInstance3D", true, false
	):
		if not m.get_parent().name.begins_with("Poles"):
			continue
		for i: int in m.multimesh.instance_count:
			if m.multimesh.get_instance_transform(i).origin.distance_to(p) < 1.0:
				return (m.global_transform * m.get_aabb().get_center()).distance_to(p)
	return INF


func _trees() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: GlbPlacement in _life.solid_source[2] as Array[GlbPlacement]:
		var at := Vector2(p.transform.origin.x, p.transform.origin.z)
		if p.group == "baeume" and _life.walls.push_out(at, 4.0) == at:
			out.append(p.transform.origin)
	return out


## The nearest of [param all] a car can reach over 14 m of free ground.
func _open_spot(all: Array[Vector3]) -> Vector3:
	var me := _modes.spot()
	all.sort_custom(
		func(a: Vector3, b: Vector3) -> bool:
			return (
				Vector2(a.x, a.z).distance_squared_to(me)
				< Vector2(b.x, b.z).distance_squared_to(me)
			)
	)
	for p: Vector3 in all:
		if _run_up(p).is_finite():
			return p
	return all[0]


## Direction from which the car gets at [param p] without hitting anything before.
func _run_up(p: Vector3) -> Vector2:
	for k: int in 32:
		var dir := Vector2.from_angle(TAU * k / 32.0)
		var free := true
		for d: int in range(4, 15):
			var at := Vector2(p.x, p.z) - dir * d
			var pose := Vector3(at.x, at.y, atan2(dir.x, dir.y))
			var boxes := _drive.standing_boxes(at)
			free = free and _life.solids.bump(pose, Vector2(1.0, 2.3), p.y).is_empty()
			for box: Vector3 in boxes:
				free = free and not CarBoxHit.overlaps(pose, box)
			free = free and _life.solids.is_open(at, p.y, PackedVector3Array(boxes))
			free = free and _life.walls.push_out(at, 2.4) == at
		if free:
			return dir
	return Vector2.INF


## Walks 4 s straight at [param goal]; the figure must never stand in it.
func _walk(label: String, goal: Vector2, y: float, keep: float) -> void:
	var near := INF
	for tries: int in 3:  # a car on the road may stand in the way
		near = await _walk_once(label, goal, y)
		if near < 2.6:
			break
	_check(near > keep and near < 2.6, "%s: bis auf %.2f m heran" % [label, near])


func _walk_once(label: String, goal: Vector2, y: float) -> float:
	var dir := _walk_dir(goal, y)
	_modes.put(goal - dir * 5.0, atan2(dir.x, dir.y), PlayerModeSwitch.Mode.FUSS)
	await _wait(1.0)
	var av := _modes.avatar
	av.camera.yaw = atan2(dir.x, dir.y) + 0.5
	var near := INF
	var t_end := Time.get_ticks_msec() + 4000
	var shot := false
	while Time.get_ticks_msec() < t_end:
		var to := (goal - _modes.spot()).normalized()
		av.camera.yaw = atan2(to.x, to.y)
		Input.action_press("move_forward")
		await get_tree().physics_frame
		near = minf(near, _modes.spot().distance_to(goal))
		if not shot and Time.get_ticks_msec() > t_end - 400:
			shot = true
			await _side_shot(label, Vector3(goal.x, y, goal.y), to)
	Input.action_release("move_forward")
	return near


## Direction from which the way to [param goal] is free.
func _walk_dir(goal: Vector2, y: float) -> Vector2:
	for k: int in 16:
		var d := Vector2.from_angle(TAU * k / 16.0)
		var start := goal - d * 5.0
		var boxes := CarReach.boxes_near(_life.vehicles, _drive.standing_boxes, start)
		if _life.solids.is_open(start, y, boxes) and _sees(goal, start, y):
			return d
	return Vector2.RIGHT


## Drives at [param p] with full throttle.
func _crash(label: String, p: Vector3) -> void:
	var dir := _run_up(p)
	if not dir.is_finite():
		_check(false, "%s: kein freier Anlauf" % label)
		return
	var from := Vector2(p.x, p.z) - dir * 14.0
	_drive.own.place(from, atan2(dir.x, dir.y))
	_drive.resume_own()
	await _wait(1.0)
	_drive.car.place(from, atan2(dir.x, dir.y))
	var top := 0.0
	var lift := 0.0
	var jump := 0.0
	var before := from
	var near := INF
	Input.action_press("car_forward")
	var t_end := Time.get_ticks_msec() + 4500
	while Time.get_ticks_msec() < t_end:
		await get_tree().physics_frame
		var ph := _drive.car.physics
		top = maxf(top, absf(ph.speed))
		lift = maxf(lift, absf(_drive.car.position.y - p.y))
		if top > 2.0:  # traffic at the start may push the car that was just put there
			jump = maxf(jump, before.distance_to(ph.position) - absf(ph.speed) / 60.0)
		before = ph.position
		near = minf(near, ph.position.distance_to(Vector2(p.x, p.z)))
		if near < 3.2:
			break
	await _wait(0.4)
	await _side_shot(label, p, dir)
	Input.action_release("car_forward")
	near = minf(near, _drive.car.physics.position.distance_to(Vector2(p.x, p.z)))
	print("  %s: Spitze %.1f m/s, Höhe %.2f, Sprung %.2f" % [label, top, lift, jump])
	_check(near > 0.9 and near < 3.4, "%s: gestoppt %.2f m davor" % [label, near])
	_check(jump < 0.6 and lift < 0.8, "%s: Auto springt nicht" % label)
	await _wait(0.8)
	await _key(KEY_E)
	await _wait(1.0)
	var at := _modes.spot()
	_check(_modes.avatar != null and _open(at), "%s: Ausstieg ist frei" % label)


## Parks with the driver's door against a house and gets out.
func _out_at_wall() -> void:
	for b: GlbPlacement in _life.solid_source[2] as Array[GlbPlacement]:
		if (
			b.transform.origin.y > 0.1
			or b.footprint.size() < 4
			or b.footprint[0].distance_to(b.footprint[1]) < 9.0
		):
			continue
		var along := (b.footprint[1] - b.footprint[0]).normalized()
		var mid := (b.footprint[0] + b.footprint[1]) * 0.5
		for s: float in [1.0, -1.0]:
			var out := along.orthogonal() * s
			var yaw := atan2(along.x, along.y) + (0.0 if s < 0.0 else PI)
			var door := Vector2(cos(yaw), -sin(yaw))
			if door.dot(out) > 0.0:
				yaw += PI
			var at := mid + out * 1.4
			if not _life.solids.bump(Vector3(at.x, at.y, yaw), Vector2(1.0, 2.3), 0.0).is_empty():
				continue
			if not _life.solids.is_open(mid + out * 4.0, 0.0):
				continue
			await _leave_at(at, yaw)
			return
	_check(false, "keine passende Hauswand")


func _leave_at(at: Vector2, yaw: float) -> void:
	_drive.own.place(at, yaw)
	_drive.resume_own()
	await _wait(0.3)
	_drive.car.place(at, yaw)
	await _wait(0.5)
	at = _drive.car.physics.position
	await _key(KEY_E)
	await _wait(1.0)
	var spot := _modes.spot()
	var dir := (spot - at).normalized()
	await _side_shot("6_ausstieg_wand", Vector3(at.x, 0.0, at.y), dir.orthogonal())
	print("  Ausstieg %.2f m neben dem Auto" % spot.distance_to(at))
	_check(_open(spot) and spot.distance_to(at) < 5.0, "Ausstieg an der Wand frei")


func _open(at: Vector2) -> bool:
	var y := _modes.avatar.position.y if _modes.avatar != null else 0.0
	return _life.solids.is_open(at, y, PackedVector3Array(_drive.standing_boxes(at)))
