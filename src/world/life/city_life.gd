class_name CityLife
extends Node3D
## Everything that stands and lives on the street network: lamps, lights, furniture, traffic,
## citizens. The world calls [method build] once [StreetBuilder] and [CityBuildings] are done.

const SEED := 6161
const CONFIG := "res://resources/config/city_config_default.tres"
## Cars per work step when spawning spread out.
const CARS_PER_STEP := 6
## Edge length of the district batches (m): coarse, so draw calls stay few.
const BATCH_CELL := 120.0

var lamps: StreetLamps = null
var controller: TrafficLightController = null
var traffic_layout: TrafficLayout = null
var walks: GraphSidewalks = null
var lanes: LaneNet = null
var router: LaneRouter = null
var vehicles: VehicleTraffic = null
## Street furniture as planned (benches, stops …), for the places people visit.
var furniture_plan: Array[StreetFurniturePlanner.FurnitureSpec] = []
## Lamps and street trees (xz).
var posts := PackedVector2Array()
## Kept-free zones in front of entrances (trees and furniture stay out).
var _doors: DoorClearance = DoorClearance.new()
var citizens: CitizenSpawner = null
var people_clock: Callable  # game clock (s) the people live by
## Building footprints (also rotated ones) for the collision of player car and figure.
var walls := FootprintGrid.new()
## Everything solid (figure, car, people); null without the Rust library.
var solids: SolidWorld = null
## What [member solids] was built from ([CitySolids]).
var solid_source: Array = []
var lots: Array[Rect2] = []
var ground: CityGroundView = null  # paving, lawns and grass; null on the server
var _spread_left := 0
var _spread_rng: RandomNumberGenerator = null
var _lights_pending: TrafficLights = null
## Frames the postponed work still waits; 0 after the first image.
var _hold := 0
## Drawn road surface on which the player car and traffic stand.
var road := RoadHeight.new()
## true: lane network and cars only in the first frame (game world; the menu needs them at once).
var defer_traffic := false
var _deferred: Array[Callable] = []  # mesh build after the first image, one per frame
## true: dedicated server without visuals; lamp, light and sign models as well as
## street furniture are omitted, positions and light control remain.
var server := false


## Builds all systems from graph, plan and buildings.
## [lamp_layout] null = recompute from the graph.
func build(
	graph: StreetGraph,
	plan: StreetPlanData,
	buildings: Array[GlbPlacement],
	lamp_layout: LampLayout = null
) -> void:
	LoadReport.step("Laternen, Ampeln und Verkehr", 0.55)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	lots = building_rects(ParkingModels.others(buildings))
	_doors = DoorClearance.build(buildings)
	walls.add_placed(ParkingModels.others(buildings))  # fill instead of replace: camera and car hold the grid
	var streets := get_parent().get_node_or_null("Streets") as StreetBuilder
	if streets != null:
		road.use_streets(streets)
	lamps = StreetLamps.new()
	lamps.name = "StreetLamps"
	add_child(lamps)
	var layout := lamp_layout if lamp_layout != null else GraphLampLayout.build(graph)
	layout = HarbourLamps.add_to(layout, _doors, graph, plan, buildings)
	if server:
		lamps.layout = layout  # only the positions; poles, heads and light for the image
	else:
		lamps.build_layout(layout, BATCH_CELL).follow(road)
	_build_traffic_lights(graph, plan)
	var blocked: Array[Vector3] = lamps.layout.positions.duplicate()
	blocked.append_array(traffic_layout.vehicle_positions)
	blocked.append_array(traffic_layout.ped_positions)
	furniture_plan = _build_decor(graph, blocked, rng, [plan, _with_kit(buildings)])
	ground = null if server else CityGroundView.attach(self, road, buildings)
	CitySolids.build(self, graph, plan, _with_kit(buildings))
	PartyShipView.attach(self)
	var places := CityPlaces.collect(_with_kit(buildings), furniture_plan)
	walks = FootpathWalks.build(graph, traffic_layout, solids, plan, walls)
	controller.crosswalks = walks.crosswalks
	_spread_rng = rng  # first start: cars, light models and people in the first frames
	if defer_traffic:
		_deferred.push_front(_build_vehicles.bind(graph, plan, rng))
	else:
		_build_vehicles(graph, plan, rng)
	var people := RandomNumberGenerator.new()
	people.seed = SEED + 1
	posts = CityPlaces.dog_posts(lamps.layout, _with_kit(buildings))
	_deferred.append(_build_citizens.bind(people, posts, places))
	_hold = 3
	RenderingServer.frame_post_draw.connect(_release, CONNECT_ONE_SHOT)


## Street furniture, planned on server too to keep RNG in sync; [param named]: plan, objects.
func _build_decor(
	graph: StreetGraph, blocked: Array[Vector3], rng: RandomNumberGenerator, named: Array
) -> Array[StreetFurniturePlanner.FurnitureSpec]:
	var specs := GraphFurniturePlanner.plan(graph, blocked, rng, _doors)
	if server:
		return specs
	var furniture := StreetFurniture.new()
	furniture.name = "StreetFurniture"
	add_child(furniture)
	_deferred.append(furniture.build_specs.bind(specs, BATCH_CELL, road, named))
	return specs


## Rebuilds only lights, lane network and cars (build mode after street changes).
func rebuild_traffic(graph: StreetGraph, plan: StreetPlanData) -> void:
	for c: Node in get_children():
		if c is TrafficLights or c == vehicles:
			remove_child(c)
			c.queue_free()
	# The initial car build not yet done is skipped, otherwise there would be two of them.
	_deferred = _deferred.filter(
		func(job: Callable) -> bool: return job.get_method() != &"_build_vehicles"
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_spread_rng = rng
	_build_traffic_lights(graph, plan)
	CitySolids.refresh(self, null, graph, plan)
	walks = FootpathWalks.build(graph, traffic_layout, solids, plan, walls)
	controller.crosswalks = walks.crosswalks
	_build_vehicles(graph, plan, rng)


func _release() -> void:
	_hold = 0


## Open work steps (postponed build, light models, cars, citizens); 0 = done.
func pending_units() -> int:
	var cars := ceili(_spread_left / float(CARS_PER_STEP))
	var people := 0 if citizens == null else citizens.pending_units()
	return _deferred.size() + int(_lights_pending != null) + cars + people


## What is being built right now (loading screen).
func step_name() -> String:
	if _spread_left > 0 or _lights_pending != null:
		return "Ampeln, Spurnetz und Verkehr"
	if citizens != null and citizens.is_spawning():
		return "Bürger:innen"
	return "Straßenmöbel und Schilder"


## One work step at once, even if traffic is resting (behind the loading screen).
func finish_step() -> void:
	_hold = 0
	if not _deferred.is_empty():
		_deferred.pop_front().call()
	elif _lights_pending != null:
		_build_pending_lights()
	elif _spread_left > 0 and vehicles != null:
		_spawn_cars()
	elif citizens != null:
		citizens.spawn_step()


func _build_pending_lights() -> void:
	var pending := _lights_pending
	_lights_pending = null
	if is_instance_valid(pending):
		pending.build(controller)


func _spawn_cars() -> void:
	var n := mini(_spread_left, CARS_PER_STEP)
	vehicles.spawn_lanes(n, router, controller, _spread_rng)
	_spread_left -= n


## Spawn the remaining cars after a rebuild spread over several frames.
func _process(_delta: float) -> void:
	if _hold > 0:
		_hold -= 1  # only after the first image (or after 3 frames without drawing)
		return
	if WorldLoadScreen.is_active():  # the loader does it after the terrain, which renews the net
		return
	if not _deferred.is_empty():
		_deferred.pop_front().call()
	if _lights_pending != null:
		_build_pending_lights()
	if _spread_left > 0 and vehicles != null and vehicles.is_processing():
		_spawn_cars()


## AI cars on the lane network; number by traffic density.
func _build_vehicles(graph: StreetGraph, plan: StreetPlanData, rng: RandomNumberGenerator) -> void:
	lanes = LaneNet.build(graph, plan, traffic_layout, walks.crossings)
	SnowTrails.lanes = lanes
	router = LaneRouter.create(lanes, rng)
	vehicles = VehicleTraffic.new()
	vehicles.bodiless = server
	vehicles.name = "Vehicles"
	vehicles.road = road
	add_child(vehicles)
	var count := VehicleTraffic.count_for_lanes(
		lanes.lane_length(), _config().max_vehicles, Settings.data.graphics.traffic_density
	)
	var first := count if _spread_rng == null else count / 12
	if lanes.pieces.is_empty():
		first = 0
	_spread_left = 0 if lanes.pieces.is_empty() else count - first
	vehicles.spawn_lanes(first, router, controller, rng)
	StationCars.attach(self, solid_source[2])
	var lights := VehicleLights.new()
	lights.name = "VehicleLights"
	vehicles.add_child(lights)
	lights.setup(vehicles)


## Light control and light models on the signalled nodes.
func _build_traffic_lights(graph: StreetGraph, plan: StreetPlanData) -> void:
	traffic_layout = GraphTrafficLayout.build(graph, plan)
	traffic_layout.block_spacing = BATCH_CELL
	controller = TrafficLightController.new()
	controller.name = "TrafficLightController"
	add_child(controller)
	controller.setup_layout(traffic_layout)
	if server:
		return  # light models for the image only; the control is enough
	var lights := TrafficLights.new()
	lights.name = "TrafficLights"
	add_child(lights)
	if _spread_rng != null:
		_lights_pending = lights  # rebuild in build mode: light models in the next image
	else:
		lights.build(controller)


## Citizens on the sidewalk graph; number by population density.
func _build_citizens(
	rng: RandomNumberGenerator, dog_posts: PackedVector2Array, places: Array
) -> void:
	citizens = CitizenSpawner.new()
	citizens.posts = dog_posts
	citizens.props = solids.points() if solids != null else PackedVector3Array()
	citizens.place_models = places[0]
	citizens.place_data = places[1]
	citizens.sight = places[2]
	citizens.bodiless = server
	citizens.clock = people_clock
	citizens.name = "Citizens"
	add_child(citizens)
	var count := CitizenSpawner.target_count(
		_config().max_citizens, Settings.data.graphics.citizen_density
	)
	citizens.spawn_spread(count, walks.graph, controller, rng)


## Buildings plus the small stuff of the city (park tables, playgrounds …).
func _with_kit(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var city: Node = get_parent().get_node_or_null("Buildings")  # [ServerCity] holds it itself
	var kit: Variant = (city if city != null else get_parent()).get(&"kit")
	return buildings + (kit as Array[GlbPlacement]) if kit is Array else buildings


## The city changed in build mode: people learn the places anew ([CityPlaces]).
func refresh_places(placed: Array[GlbPlacement]) -> void:
	CitySolids.refresh(self, placed)
	StationCars.attach(self, placed)
	if citizens == null:
		return
	var places := CityPlaces.collect(placed, furniture_plan)
	citizens.place_models = places[0]
	citizens.place_data = places[1]
	citizens.sight = places[2]
	if citizens.crowd != null:
		citizens.crowd.call(&"set_places", places[0], places[1])


static func _config() -> CityConfig:
	return load(CONFIG) as CityConfig


## Bounding rectangle per building footprint (xz).
static func building_rects(buildings: Array[GlbPlacement]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: GlbPlacement in buildings:
		if b.footprint.size() < 3 or YardModels.has(YardModels.key_of(b)):
			continue
		var r := Rect2(b.footprint[0], Vector2.ZERO)
		for q: Vector2 in b.footprint:
			r = r.expand(q)
		out.append(r)
	return out


## Kept-free zones in front of the entrances (parked cars keep out of them too).
func door_zones() -> DoorClearance:
	return _doors
