class_name CitizenSpawner
extends Node3D
## Spawns the citizens of a city.
##
## The start nodes come from the sidewalk graph; the network filter lets sidewalks
## arise only in built-up areas, so nobody starts in the countryside.


## Number of citizens per city size and density (0..1).
static func target_count(max_citizens: int, density: float) -> int:
	return roundi(max_citizens * clampf(density, 0.0, 1.0))


## Every this many frames the crowd sim learns the time of day.
const HOURS_EVERY := 60

## Citizens per frame when spawning spread out.
const SPREAD_PER_FRAME := 12

## All spawned citizens.
var citizens: Array[Citizen] = []
## Offenes verteiltes Erzeugen (count, graph, traffic, rng); leer = fertig.
var _pending: Dictionary = {}
## Further centres full of activity (guests in multiplayer, [TrafficFeed]).
var extra_origins: Array[Vector3] = []
## true: the server computes, [TrafficMirror] places the people.
var mirrored: bool = false
## true: without a camera (server); only [member extra_origins] keep figures awake.
var headless: bool = false
## Without a camera: levels recomputed only every so many seconds (0 = every frame). Guests move
## slowly compared with the level boundaries; this way the server saves the most work.
var headless_activity_every: float = 0.0
var _activity_wait: float = 0.0
## true: people without body and dog (server without visuals), see [member
## VehicleTraffic.bodiless]. Only with the brains in Rust.
var bodiless := false
## The player on foot: people make room for them and stumble aside when bumped (Rust only).
var bumper: Node3D = null
## Gehirne in Rust ([NativeCrowd]); null = GDScript ([CitizenBrain]).
var crowd: RefCounted = null
## Parked cars Vector3(x, z, yaw) people walk around ([method set_parked_cars]).
var parked_cars := PackedVector3Array()
## Places people stop by ([method CityPlaces.collect]): model names and
## `x, z, facing x, facing z` per model; handed to the crowd sim.
var place_models := PackedStringArray()
var place_data := PackedFloat32Array()
## Lamps and trees (xz) the dogs can mark; handed to the crowd sim.
var posts := PackedVector2Array()
## Lamps, trunks, benches … as (x, z, radius): people walk around them.
var props := PackedVector3Array()
## Lights for the brains in Rust (cycle times).
var lights_controller: TrafficLightController = null
## Game clock in seconds for the time of day the people live by; without it the clock of the
## lights (multiplayer), without that the start time.
var clock: Callable
## Moves far sleepers near the camera ([CitizenRecycler]); off in tests.
var recycle := true
## Buildings hiding what is behind them, for the recycler ([CityPlaces.collect]).
var sight: SightBlockers = null
var _recycler := CitizenRecycler.new()
## People the density option asks for ([method set_wanted]); -1 = all that were spawned.
var wanted := -1
var _graph: SidewalkGraph = null


## Spawns [count] citizens on random start nodes of the graph.
## Nothing is spawned without nodes in the graph; the sidewalk height comes from the graph.
func spawn(
	count: int, graph: SidewalkGraph, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> void:
	spawn_spread(count, graph, traffic, rng, maxi(count, 1))


## Like [method spawn], but spread out: [per_frame] immediately (0 = only from the next
## frame), then [constant SPREAD_PER_FRAME] per frame; groups as soon as all are there.
func spawn_spread(
	count: int,
	graph: SidewalkGraph,
	traffic: TrafficLightController,
	rng: RandomNumberGenerator,
	per_frame: int = 0
) -> void:
	if graph.nodes.is_empty():
		return
	_graph = graph
	_pending = {"count": count, "graph": graph, "traffic": traffic, "rng": rng}
	if crowd == null and citizens.is_empty():
		crowd = NativeCrowd.create(graph, traffic, rng)
		crowd.call(&"set_posts", posts)
		crowd.call(&"set_parked_cars", parked_cars)
		crowd.call(&"set_props", props)
		NativeCrowd.send_hours(self)
		crowd.call(&"set_places", place_models, place_data)
		lights_controller = traffic
	if per_frame > 0:
		_pending_step(per_frame)


## New target in the running game ([DensityControl]): missing people are added alone (groups
## are formed at the start), too many are parked by [CitizenRecycler].
func set_wanted(count: int) -> void:
	wanted = count
	if count > citizens.size() and crowd != null and _pending.is_empty() and _graph != null:
		var rng := RandomNumberGenerator.new()
		_pending = {
			"count": count, "graph": _graph, "traffic": lights_controller, "rng": rng, "alone": true
		}


## true while citizens are still waiting to appear.
func is_spawning() -> bool:
	return not _pending.is_empty()


## Open steps of [constant SPREAD_PER_FRAME] citizens each.
func pending_units() -> int:
	if _pending.is_empty():
		return 0
	var left: int = int(_pending["count"]) - citizens.size()
	return maxi(1, ceili(left / float(SPREAD_PER_FRAME)))


## Spawn one step immediately (even if the citizens are resting).
func spawn_step() -> void:
	if not _pending.is_empty():
		_pending_step(SPREAD_PER_FRAME)


func _pending_step(n: int) -> void:
	var count: int = _pending["count"]
	var graph: SidewalkGraph = _pending["graph"]
	var rng: RandomNumberGenerator = _pending["rng"]
	var stop := mini(citizens.size() + n, count)
	for i: int in range(citizens.size(), stop):
		if crowd != null:
			citizens.append(NativeCrowd.spawn_one(self, i, graph, rng))
			continue
		var citizen := Citizen.new()
		citizen.name = "Citizen%d" % i
		var profile: CitizenProfile = CitizenProfileGenerator.generate(rng)
		var start_node: int = rng.randi_range(0, graph.nodes.size() - 1)
		add_child(citizen)
		citizen.setup(profile, graph, _pending["traffic"], rng, i, start_node)
		citizens.append(citizen)
	if citizens.size() >= count:
		var alone: bool = _pending.get("alone", false)
		_pending = {}
		if not alone:
			_group(count, rng)


func _group(count: int, rng: RandomNumberGenerator) -> void:
	if crowd != null:
		NativeCrowd.group(self, count, rng)
		return
	var plan: Array[int] = GroupPlanner.plan(count, rng)
	var slots: Array[int] = []
	slots.resize(count)
	slots.fill(0)
	for i: int in citizens.size():
		var leader_idx: int = plan[i]
		if leader_idx < 0:
			continue
		slots[i] = slots[leader_idx] + 1
		slots[leader_idx] = slots[i]
		citizens[i].follow(citizens[leader_idx], slots[i])
		citizens[i].advance(0.0)


## The level per citizen; 0 is the full level, so [resize] is enough.
var _levels: Array[int] = []
## Frame counter since the last update.
var _frame: int = 0


## The viewport's camera or null without a viewport.
func _camera() -> Camera3D:
	var vp: Viewport = get_viewport()
	return null if vp == null else vp.get_camera_3d()


## Grades all citizens by their distance to [origin]: coarse and sleeping ones
## stop their own frame time, sleeping ones are invisible.
func _apply_activity(origin: Vector3) -> void:
	_levels.resize(citizens.size())
	var parked := PackedByteArray()
	if crowd != null:
		parked = crowd.call(&"parked")
	for i: int in citizens.size():
		var at := citizens[i].global_position
		var lvl: int = ActivityLevel.level(ActivityLevel.nearest(at, origin, extra_origins))
		if i < parked.size() and parked[i] == 1:
			lvl = ActivityLevel.SLEEP  # beyond the budget around the player
		var slept := _levels[i] == ActivityLevel.SLEEP
		_levels[i] = lvl
		if lvl == ActivityLevel.FULL:
			citizens[i].process_mode = PROCESS_MODE_INHERIT
		else:
			citizens[i].process_mode = PROCESS_MODE_DISABLED
		# Awake people show or hide themselves (they go into buildings).
		if lvl == ActivityLevel.SLEEP or slept:
			citizens[i].visible = lvl != ActivityLevel.SLEEP


## By activity level: full citizens run in their own frame time,
## coarse ones only every 4th frame with four times the time, sleeping ones not at all.
func _process(delta: float) -> void:
	ServerProfil.begin("leute")
	_process_people(delta)
	ServerProfil.end("leute")


func _process_people(delta: float) -> void:
	if not _pending.is_empty():
		_pending_step(SPREAD_PER_FRAME)
	if mirrored:
		return
	_levels.resize(citizens.size())
	var cam: Camera3D = _camera()
	if cam != null:
		if recycle and _pending.is_empty():
			_recycler.camera = cam
			_recycler.sight = sight
			_recycler.process(self, _graph, cam.global_position, delta)
		_apply_activity(cam.global_position)
	elif headless:
		_activity_wait -= delta
		if _activity_wait <= 0.0 or _levels.size() != citizens.size():
			_activity_wait = headless_activity_every
			if recycle and _pending.is_empty():
				_recycler.process_guests(self, _graph)
			_apply_activity(Vector3.INF)
	if crowd != null:
		if _frame % HOURS_EVERY == 0:
			NativeCrowd.send_hours(self)
		NativeCrowd.step(self, _levels, delta)
		_frame += 1
		return
	if _frame % ActivityLevel.COARSE_EVERY == 0:
		for i: int in citizens.size():
			if _levels[i] == ActivityLevel.COARSE:
				citizens[i].advance(ActivityLevel.scaled_delta(_levels[i], delta))
	_frame += 1


## One step of all people at full level (tests, reference run).
func step(delta: float) -> void:
	_levels.resize(citizens.size())
	if crowd != null:
		NativeCrowd.step(self, _levels, delta)
		return
	for c: Citizen in citizens:
		c.advance(delta)


## Parked cars as obstacles for the people (also before the crowd exists).
func set_parked_cars(poses: PackedVector3Array) -> void:
	parked_cars = poses
	if crowd != null:
		crowd.call(&"set_parked_cars", poses)
