class_name ServerCity
extends Node3D
## The city of the dedicated server (docs/multiplayer/TRAFFIC_SYNC.md, phase 2): streets,
## lights, cars and people as in the game, buildings only as data and without visuals. The
## server computes traffic and people for all guests from it ([TrafficFeed]). Everything
## stands on the terrain of the map, as in the players' games ([ServerStreets]).

## Activity levels of the figures are recomputed only every so many seconds (see [ActivityLevel]).
const ACTIVITY_EVERY := 0.5
## Cars compute at most ten times per second; guests receive them five times ([TrafficFeed]).
const CAR_STEP := 0.1

var streets: ServerStreets
var life: CityLife
## Buildings and small stuff of the map as data only (no meshes; [BuildingMeta] stands in
## for the models the server package lacks): people go into shops, live in homes and
## linger at doorsteps as for the players.
var buildings: Array[GlbPlacement] = []
var kit: Array[GlbPlacement] = []
var fences: Array[PackedVector2Array] = []
## false: leaves out the terrain of the map (the recorded reference run is flat).
var terrain := true
## true: no guest online, cars and people stand still (saves CPU, e.g. on the Pi).
var idle := false


## Builds the map from [param dir] ("" = Neontal); the lights follow [param clock]
## (seconds of the server clock). Call only once in the tree.
func build(dir: String, clock: Callable) -> void:
	var tree := get_tree() if is_inside_tree() else null
	if tree != null:
		if not tree.node_added.is_connected(_quiet_visual):
			tree.node_added.connect(_quiet_visual)
		for n: Node in tree.root.find_children("*", "", true, false):
			_quiet_visual(n)
	MapSource.active_dir = "" if dir == MapSource.NEONTAL_DIR else dir
	MapSource.reset()
	streets = ServerStreets.create(MapSource.LEGACY_PLAN, terrain)
	life = CityLife.new()
	life.name = "CityLife"
	life.server = true
	add_child(life)
	var city := CityPlan.load_or_plan(CityBuildings.PLAN)
	buildings = city.placements
	kit = city.kit
	fences = city.fences
	life.road.use_surfaces(streets.surfaces, streets.ground)
	if not streets.is_lifted():
		life.build(streets.graph, streets.plan, buildings, streets.lamps)
	else:
		_build_on_terrain()
	life.controller.clock = clock


## In the order of the game, so that both get the same cars, people and furniture: planned on
## the flat network, then lights, lane network and cars on the terrain.
func _build_on_terrain() -> void:
	buildings = ParkingGround.all_lifted(buildings, streets.ground, true)
	kit = ParkingGround.all_lifted(kit, streets.ground, false)
	life.defer_traffic = true
	life.build(streets.flat_graph, streets.flat_plan, buildings, streets.lamps)
	life.rebuild_traffic(streets.graph, streets.plan)


## Figures far from all guests compute coarsely (cars) or sleep (people).
func _process(_delta: float) -> void:
	if life == null:
		return
	if life.vehicles != null:
		life.vehicles.headless = true
		life.vehicles.headless_activity_every = ACTIVITY_EVERY
		life.vehicles.headless_step_every = CAR_STEP
	if life.citizens != null:
		life.citizens.headless = true
		life.citizens.headless_activity_every = ACTIVITY_EVERY
	_set_idle(_no_guests())


## No guest keeps figures awake; only once everything is spawned (spawning runs within the frame).
func _no_guests() -> bool:
	if life == null or life.pending_units() > 0 or life.vehicles == null or life.citizens == null:
		return false
	return life.vehicles.extra_origins.is_empty() and life.citizens.extra_origins.is_empty()


func _set_idle(on: bool) -> void:
	if on == idle:
		return
	idle = on
	var mode := PROCESS_MODE_DISABLED if on else PROCESS_MODE_INHERIT
	life.vehicles.process_mode = mode
	life.citizens.process_mode = mode
	print("SERVER Stadt %s" % ("ruht (kein Gast)" if on else "läuft"))


## Nodes for visuals only do not compute on the server.
static func _quiet_visual(n: Node) -> void:
	if (
		n is QuarterBatchNode
		or n is FarBatchNode
		or n is LightBudget
		or n is VehicleLights
		or n is FpsOverlay
	):
		n.process_mode = PROCESS_MODE_DISABLED


## Cars and people, once all are spawned (for log and tests).
func counts() -> Vector2i:
	var cars := 0 if life.vehicles == null else life.vehicles.vehicles.size()
	var people := 0 if life.citizens == null else life.citizens.citizens.size()
	return Vector2i(cars, people)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_quiet_visual):
		get_tree().node_added.disconnect(_quiet_visual)
