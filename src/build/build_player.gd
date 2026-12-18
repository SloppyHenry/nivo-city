class_name BuildPlayer
extends RefCounted
## When switching to play, places the player car on the street near the
## player start (if set), otherwise near the camera point.


## Start point for the player car: the set [member MapData.player_start] or [param spot].
static func start_point(map: MapData, spot: Vector2) -> Vector2:
	if map != null and bool(map.player_start.get("gesetzt", false)):
		return Vector2(float(map.player_start.get("x", 0.0)), float(map.player_start.get("z", 0.0)))
	return spot


## Replaces the nearest AI car with the player car. If [member MapData.player_start]
## is set, it takes precedence over [param spot] (camera point xz).
static func put_car(
	map: MapData, life: CityLife, drive: DriveController, modes: PlayerModeSwitch, spot: Vector2
) -> void:
	var s := MapGeometry.nearest_street(map, start_point(map, spot))
	var traffic: VehicleTraffic = life.vehicles
	if s.is_empty() or traffic == null or traffic.vehicles.is_empty():
		return
	var pos: Vector2 = s["pos"]
	var best: Vehicle = null
	var best_d := INF
	for v: Vehicle in traffic.vehicles:
		var d := Vector2(v.position.x, v.position.z).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = v
	modes.jumped.emit()
	drive.start(best)
	var dir: Vector2 = s["dir"]
	drive.car.place(pos, atan2(dir.x, dir.y))
	modes.mode = PlayerModeSwitch.Mode.AUTO
	modes.mode_changed.emit(modes.mode)


## Citizens and traffic visible/active ([param on]) or resting, plus the [param nodes].
static func set_processing(on: bool, life: CityLife, nodes: Array) -> void:
	var m := Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for n: Node3D in [life.vehicles, life.citizens]:
		if n != null:
			n.process_mode = m
			n.visible = on
	for n: Node in nodes:
		n.process_mode = m


## Play-HUD nodes that read the gamepad themselves ([PadHud]): they would turn LB/RB into
## window keys while building, so they rest with the rest of the play mode.
static func pad_huds(world: Node) -> Array:
	var hud := world.get_node_or_null("Hud")
	return (
		[] if hud == null else hud.get_children().filter(func(n: Node) -> bool: return n is PadHud)
	)
