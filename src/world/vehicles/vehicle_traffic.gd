class_name VehicleTraffic
extends Node3D
## Spawns and controls the AI cars of the city; computes for each car the
## distance to the car ahead.

## Minimum distance between two cars when spawning, in m.
const MIN_SPAWN_DISTANCE: float = 8.0
## Maximum number of rolls per car when spawning.
const SPAWN_TRIES: int = 40
## Placeholder for "no obstacle ahead of this car".
const NO_GAP: float = INF
## Lane metres per AI car at full density (busy, but with room to drive).
const LANE_M_PER_CAR: float = 45.0

## > 0: upper limit for AI cars set by the server admin, instead of [member CityConfig.max_vehicles].
static var car_limit: int = 0

## Alle erzeugten Autos.
var vehicles: Array[Vehicle] = []
## Optional further road user (e.g. the player's car): its
## xz position counts as an obstacle for all cars.
var obstacle: Node3D = null
## Drawn road surface for the cars (see [Vehicle]).
var road: RoadHeight = null
## Further centres full of activity (guests in multiplayer, [TrafficFeed]).
var extra_origins: Array[Vector3] = []
## Further obstacles in xz (the guests' cars), and the game's own (taxis driving and waiting).
var extra_obstacles: Array[Vector2] = []
var local_obstacles: Array[Node3D] = []
## true: the server computes, [TrafficMirror] places the cars ([method step] rests).
var mirrored: bool = false
## true: without a camera (server); only [member extra_origins] keep figures awake.
var headless: bool = false
## Without a camera: levels recomputed only every so many seconds (0 = every frame). Guests move
## slowly compared with the level boundaries; this way the server saves the most work.
var headless_activity_every: float = 0.0
var _activity_wait: float = 0.0
## Without a camera: at most one compute step per so many seconds (0 = every frame); the
## time in between is collected into the next step.
var headless_step_every: float = 0.0
var _step_time: float = 0.0
## true: cars without a body (server without visuals); every change of position would
## otherwise run through all children down to the render server.
var bodiless := false
## The next vehicle ID.
var _next_id: int = 0
## Rust traffic ([code]TrafficSimNative[/code], [method LaneSim.create_traffic]); null =
## GDScript drivers ([LaneDriver]). Set only on the first spawn.
var sim: RefCounted = null
## State of all cars from Rust after the last step ([NativeDriver] reads from it).
var native_state := PackedFloat32Array()
var native_stride: int = 24
var driven_ms := 0.0  # Time the Rust traffic has driven (its clock).
## Articulated buses among [member vehicles] of the Rust traffic.
var articulated: Array[Vehicle] = []
## Hands the streets of the build mode to [member sim].
var road_feed := RoadFeed.new()
## Lights for the Rust traffic (cycle times, occupied crossings).
var lights_controller: TrafficLightController = null


## Target count from maximum count and density (0..1).
static func target_count(max_vehicles: int, density: float) -> int:
	return roundi(max_vehicles * clampf(density, 0.0, 1.0))


## Count for [param lane_m] metres of lane: one car per [constant LANE_M_PER_CAR], at most
## [param max_vehicles] (or [member car_limit] if set), and of these the share [param density].
static func count_for_lanes(lane_m: float, max_vehicles: int, density: float) -> int:
	var cap := car_limit if car_limit > 0 else max_vehicles
	return target_count(mini(cap, roundi(maxf(lane_m, 0.0) / LANE_M_PER_CAR)), density)


## Up to [count] cars on random lanes of the
## [LaneNet], each at a distance of [constant MIN_SPAWN_DISTANCE] from the others.
func spawn_lanes(
	count: int, router: LaneRouter, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> void:
	if router.net.pieces.is_empty():
		return
	if sim == null and vehicles.is_empty() and LaneSim.active():
		sim = LaneSim.create_traffic(router, traffic, rng)
		native_stride = ClassDB.class_get_integer_constant(&"TrafficSimNative", &"STRIDE")
		lights_controller = traffic
		NativeTraffic.setup_road(self)
	if sim != null:
		NativeTraffic.spawn(self, count)
		return
	for _i: int in count:
		var driver := LaneDriver.new()
		var fits := false
		for _try: int in SPAWN_TRIES:
			var lane := router.random_lane(rng)
			if lane < 0:
				continue
			var start := rng.randf() * router.net.pieces[lane].length
			driver.setup_lane(router, traffic, rng, _next_id, lane, start)
			fits = _fits(driver)
			if fits:
				break
		if fits:
			add_driver(driver, VehicleParts.random_color(rng))


## Attaches a car with a finished driver. [param bay_id], [param color], [param typ]: car of a bay.
func add_driver(
	driver: VehicleDriver, color: Color, bay_id: int = -1, typ: StringName = &""
) -> Vehicle:
	var vehicle := Vehicle.new()
	var id := bay_id if bay_id >= 0 else _next_id
	vehicle.name = "Vehicle%d" % id
	add_child(vehicle)
	var type := typ if bay_id >= 0 else VehicleModels.ai_type_for(id)
	var paint := color if bay_id >= 0 else VehicleParts.color_for(id)
	vehicle.setup(driver, paint, road, not bodiless, type)
	vehicles.append(vehicle)
	_next_id += int(bay_id < 0)
	return vehicle


## Is this driver's position far enough from all cars so far?
func _fits(driver: VehicleDriver) -> bool:
	var pos: Vector2 = driver.position()
	for other: Vehicle in vehicles:
		if pos.distance_to(other.driver.position()) < MIN_SPAWN_DISTANCE:
			return false
	return true


## The level per car; 0 is the full level, so [resize] is enough.
var _levels := PackedByteArray()
## Frame counter since the last update.
var _frame: int = 0


## The frame positions of all cars, freshly collected.
func _frame_positions() -> Array[Vector2]:
	var pos: Array[Vector2] = []
	for vehicle: Vehicle in vehicles:
		pos.append(vehicle.driver.position())
	return pos


## The frame headings of all cars, freshly collected.
func _frame_headings() -> Array[Vector2]:
	var head: Array[Vector2] = []
	for vehicle: Vehicle in vehicles:
		head.append(vehicle.driver.heading())
	return head


## The gap to the car ahead of car [index] with the frame values [pos] and [head].
func _gap_with(index: int, pos: Array[Vector2], head: Array[Vector2]) -> float:
	var best: float = NO_GAP
	for other: int in vehicles.size():
		if other == index:
			continue
		var gap: float = VehicleDriver.pair_gap(index, other, pos[index], head[index], pos[other])
		if gap < best:
			best = gap
	for o: Vector2 in obstacle_points():
		best = minf(best, VehicleDriver.gap_to(pos[index], head[index], o))
	return best


## Obstacles that are no AI car (xz): the player's car, the guests' cars, the taxis.
func obstacle_points() -> PackedVector2Array:
	var out := PackedVector2Array(extra_obstacles)
	if is_instance_valid(obstacle):
		out.append(Vector2(obstacle.position.x, obstacle.position.z))
	for n: Node3D in local_obstacles:
		if is_instance_valid(n) and n.visible:
			var p := n.global_position if n.is_inside_tree() else n.position
			out.append(Vector2(p.x, p.z))
	return out


## The viewport's camera or null without a viewport.
func _camera() -> Camera3D:
	return null if get_viewport() == null else get_viewport().get_camera_3d()


## Grades all cars by their distance to [origin]. Cars never sleep: streets can be seen from afar,
## a hidden car would vanish in the middle of the picture; distant ones compute only coarsely.
func _apply_activity(origin: Vector3) -> void:
	if sim != null:
		_levels = NativeTraffic.grade(self, origin)
		return
	_levels.resize(vehicles.size())
	for i: int in vehicles.size():
		var dist := ActivityLevel.nearest(vehicles[i].global_position, origin, extra_origins)
		_levels[i] = mini(ActivityLevel.level(dist), ActivityLevel.COARSE)
		vehicles[i].visible = true


## Cars in view must not jump to another lane ([member LaneDriver.watched]).
func _mark_watched(cam: Camera3D) -> void:
	if sim != null:
		NativeTraffic.mark_watched(self, cam)
		return
	for vehicle: Vehicle in vehicles:
		var driver := vehicle.driver as LaneDriver
		if driver != null:
			driver.watched = cam.is_position_in_frustum(vehicle.global_position)


## Controls all cars by their activity level.
func _process(delta: float) -> void:
	if mirrored:
		return
	ServerProfil.begin("autos")
	_process_cars(delta)
	ServerProfil.end("autos")


func _process_cars(delta: float) -> void:
	var cam: Camera3D = _camera()
	if cam != null:
		_apply_activity(cam.global_position)
		_mark_watched(cam)
	elif headless:
		_activity_wait -= delta
		if _activity_wait <= 0.0 or _levels.size() != vehicles.size():
			_activity_wait = headless_activity_every
			_apply_activity(Vector3.INF)
		_step_time += delta
		if _step_time < headless_step_every:
			return
		delta = _step_time
		_step_time = 0.0
	step(delta)


## Progress: first collect the frame values of all cars, then each moves forward; coarse ones only
## every 4th frame with four times the time.
func step(delta: float) -> void:
	if _levels.size() != vehicles.size():
		_levels.resize(vehicles.size())
		_levels.fill(ActivityLevel.FULL)
	if sim != null:
		NativeTraffic.step(self, _levels, delta)
		_frame += 1
		return
	var pos: Array[Vector2] = _frame_positions()
	var head: Array[Vector2] = _frame_headings()
	var tick: bool = _frame % ActivityLevel.COARSE_EVERY == 0
	if _frame % LaneShift.EVERY == 0:
		LaneShift.run(_lane_drivers())
	var cone := _native_gaps(pos, head)
	var gaps := LaneGaps.pass_each_other(vehicles, pos, head, obstacle_points(), cone)
	var queue := LaneGaps.of(vehicles)
	for i: int in vehicles.size():
		var lvl: int = _levels[i]
		if lvl == ActivityLevel.SLEEP or (lvl == ActivityLevel.COARSE and not tick):
			continue
		var gap := gaps[i] if not gaps.is_empty() else _gap_with(i, pos, head)
		gap = minf(gap, queue[i])
		vehicles[i].advance(ActivityLevel.scaled_delta(lvl, delta), gap)
	_frame += 1


## Test helper: piece, distance and speed of car [param i] (Rust or [LaneDriver]).
func lane_state(i: int) -> Array:
	if sim != null:
		var all: PackedFloat64Array = sim.call(&"lane_state")
		return [int(all[i * 3]), all[i * 3 + 1], all[i * 3 + 2]]
	var d := vehicles[i].driver as LaneDriver
	return [d.piece, d.s, d.speed]


## All gaps at once in Rust ([CarGaps]); empty if Rust is missing.
func _native_gaps(pos: Array[Vector2], head: Array[Vector2]) -> PackedFloat32Array:
	if not CarGaps.active():
		return PackedFloat32Array()
	return CarGaps.all(PackedVector2Array(pos), PackedVector2Array(head), obstacle_points())


func _lane_drivers() -> Array[LaneDriver]:
	var out: Array[LaneDriver] = []
	for v: Vehicle in vehicles:
		var d := v.driver as LaneDriver
		if d != null:
			out.append(d)
	return out


## Free bumper distance to what is ahead of this car now ([constant NO_GAP] if nothing is).
func lead_gap_of(vehicle: Vehicle) -> float:
	var index: int = vehicles.find(vehicle)
	return NO_GAP if index < 0 else _gap_with(index, _frame_positions(), _frame_headings())


## Removes a car from the city (e.g. when the player takes it over).
func remove_vehicle(vehicle: Vehicle) -> void:
	if NativeTraffic.remove(self, vehicle):
		return
	var lane := vehicle.driver as LaneDriver
	if lane != null:
		lane.release_gate()
	vehicles.erase(vehicle)
	vehicle.queue_free()
