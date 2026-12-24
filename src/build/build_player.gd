class_name BuildPlayer
extends RefCounted
## When switching to play, places the player car on the street near the
## player start (if set), otherwise near the camera point. "Hier starten" ([method request_here])
## starts right under the camera instead, on foot or in the car ([ProbeStart]).

## Terrain for the next "Hier starten"; null = normal start.
static var here_field: HeightField = null
static var here_pending := false
## Last "Hier starten" ([method ProbeStart.choose]); {} before the first.
static var last_here: Dictionary = {}
## Editor camera {spot, height} to return to after "Hier starten"; {} = none.
static var here_return: Dictionary = {}


## The next switch to play starts under the camera (terrain [param field] for the checks).
static func request_here(field: HeightField) -> void:
	here_field = field
	here_pending = true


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
	if here_pending:
		here_pending = false
		if put_here(map, life, drive, modes, spot):
			return
	car_at(MapGeometry.nearest_street(map, start_point(map, spot)), life, drive, modes)


## Takes the AI car nearest to street point [param s] {pos, dir} as the player car there.
static func car_at(
	s: Dictionary, life: CityLife, drive: DriveController, modes: PlayerModeSwitch
) -> bool:
	var traffic: VehicleTraffic = life.vehicles
	if s.is_empty() or traffic == null or traffic.vehicles.is_empty():
		return false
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
	if GameContext.net_mode == GameContext.Net.JOIN:
		# The server still drives it: back into the traffic shown, and nobody gets in again.
		TakenTraffic.restore(traffic, drive.number)
		drive.number = -1
		drive.vanishes = true
	var dir: Vector2 = s["dir"]
	drive.car.place(pos, atan2(dir.x, dir.y))
	modes.mode = PlayerModeSwitch.Mode.AUTO
	modes.mode_changed.emit(modes.mode)
	return true


## Citizens and traffic visible/active ([param on]) or resting, plus the [param nodes].
static func set_processing(on: bool, life: CityLife, nodes: Array) -> void:
	var m := Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for n: Node3D in [life.vehicles, life.citizens]:
		if n != null:
			n.process_mode = m
			n.visible = on
	for n: Node in nodes:
		n.process_mode = m


## Play nodes that read the gamepad themselves: [PadHud] would turn LB/RB into window keys,
## [TaxiService] takes RB (taxi_call) while the player stands on foot, which he always does
## since the bird view is gone. While building they rest with the rest of the play mode.
static func pad_readers(world: Node) -> Array:
	var out: Array = []
	var hud := world.get_node_or_null("Hud")
	if hud != null:
		out.append_array(hud.get_children().filter(func(n: Node) -> bool: return n is PadHud))
	var taxi := world.get_node_or_null("TaxiService")
	if taxi != null:
		out.append(taxi)
	return out


## "Hier starten" at camera point [param spot]; false if the car could not be taken.
static func put_here(
	map: MapData, life: CityLife, drive: DriveController, modes: PlayerModeSwitch, spot: Vector2
) -> bool:
	var c := ProbeStart.checks(map, here_field, life.walls)
	last_here = ProbeStart.choose(spot, c["blocked"], c["street"])
	var pos: Vector2 = last_here["pos"]
	if last_here["kind"] == ProbeStart.Kind.CAR:
		var dir := Vector2(sin(float(last_here["yaw"])), cos(float(last_here["yaw"])))
		if car_at({"pos": pos, "dir": dir}, life, drive, modes):
			return true
		last_here["kind"] = ProbeStart.Kind.FOOT
	modes.put(pos, float(last_here["yaw"]), PlayerModeSwitch.Mode.FUSS)
	return true
