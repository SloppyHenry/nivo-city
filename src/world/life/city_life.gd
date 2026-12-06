class_name CityLife
extends Node3D
## Alles, was auf dem neuen Straßennetz steht und lebt (E4): Laternen, Ampeln,
## Straßenmöbel, Neonschilder; später Verkehr und Bürger:innen. Die Welt ruft
## [method build] auf, sobald [StreetBuilder] und [CityBuildings] fertig sind.

const SEED := 6161
const CONFIG := "res://resources/config/city_config_default.tres"
## Autos je Arbeitsschritt beim verteilten Erzeugen.
const CARS_PER_STEP := 6
## Kantenlänge der Viertel-Batches (m): grob, damit die Draw Calls klein bleiben.
const BATCH_CELL := 120.0

var lamps: StreetLamps = null
var controller: TrafficLightController = null
var traffic_layout: TrafficLayout = null
var walks: GraphSidewalks = null
var lanes: LaneNet = null
var router: LaneRouter = null
var vehicles: VehicleTraffic = null
## Bürger:innen (S3.5); null, solange es keine gibt.
var citizens: CitizenSpawner = null
## Gebäudegrundrisse (auch gedrehte) für die Kollision von Spielerauto und Figur.
var walls := FootprintGrid.new()
var lots: Array[Rect2] = []
var _spread_left := 0
var _spread_rng: RandomNumberGenerator = null
var _lights_pending: TrafficLights = null
## Frames, die die verschobene Arbeit noch wartet; 0 nach dem ersten Bild.
var _hold := 0
## Gezeichnete Fahrbahn, auf der Spielerauto und Verkehr stehen.
var road := RoadHeight.new()
## true: Spurnetz und Autos erst im ersten Frame (Spielwelt; das Menü braucht sie sofort).
var defer_traffic := false
## Mesh-Aufbau nach dem ersten Bild (Möbel, Schilder): einer je Frame.
var _deferred: Array[Callable] = []
## true: dedizierter Server ohne Bild; Laternen-, Ampel- und Schildermodelle sowie
## Straßenmöbel entfallen, Positionen und Ampelsteuerung bleiben.
var server := false


## Baut alle Systeme aus Graph, Plan und Gebäuden.
## [lamp_layout] null = aus dem Graphen neu berechnen.
func build(
	graph: StreetGraph,
	plan: StreetPlanData,
	buildings: Array[GlbPlacement],
	lamp_layout: LampLayout = null
) -> void:
	LoadReport.step("Laternen, Ampeln und Verkehr", 0.55)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	lots = building_rects(buildings)
	walls.add_placed(buildings)  # füllen statt ersetzen: Kamera und Auto halten das Raster
	var streets := get_parent().get_node_or_null("Streets") as StreetBuilder
	if streets != null:
		road.use_streets(streets)
	lamps = StreetLamps.new()
	lamps.name = "StreetLamps"
	add_child(lamps)
	var layout := lamp_layout if lamp_layout != null else GraphLampLayout.build(graph)
	if server:
		lamps.layout = layout  # nur die Positionen; Masten, Köpfe und Licht fürs Bild
	else:
		lamps.build_layout(layout, BATCH_CELL)
	_build_traffic_lights(graph, plan)
	var blocked: Array[Vector3] = lamps.layout.positions.duplicate()
	blocked.append_array(traffic_layout.vehicle_positions)
	blocked.append_array(traffic_layout.ped_positions)
	_build_decor(graph, buildings, blocked, rng)
	walks = GraphSidewalks.build(graph, traffic_layout)
	controller.crosswalks = walks.crosswalks
	_spread_rng = rng  # Erststart: Autos, Ampelmodelle und Leute in den ersten Frames
	if defer_traffic:
		_deferred.push_front(_build_vehicles.bind(graph, plan, rng))
	else:
		_build_vehicles(graph, plan, rng)
	var people := RandomNumberGenerator.new()
	people.seed = SEED + 1
	_deferred.append(_build_citizens.bind(people))
	_hold = 3
	RenderingServer.frame_post_draw.connect(_release, CONNECT_ONE_SHOT)


## Straßenmöbel und Neonschilder: nur fürs Bild, nach dem ersten Frame. Der Server plant
## sie trotzdem, damit [param rng] danach denselben Stand hat wie im Spiel.
func _build_decor(
	graph: StreetGraph,
	buildings: Array[GlbPlacement],
	blocked: Array[Vector3],
	rng: RandomNumberGenerator
) -> void:
	var specs := GraphFurniturePlanner.plan(graph, blocked, rng)
	var sign_plan := GraphSignPlanner.plan(graph, buildings, rng)
	if server:
		return
	var furniture := StreetFurniture.new()
	furniture.name = "StreetFurniture"
	add_child(furniture)
	_deferred.append(furniture.build_specs.bind(specs, BATCH_CELL))
	var signs := NeonSigns.new()
	signs.name = "NeonSigns"
	add_child(signs)
	_deferred.append(signs.build.bind(sign_plan, BATCH_CELL))


## Nur Ampeln, Spurnetz und Autos neu (Bau-Modus nach Straßenänderungen). Laternen, Möbel,
## Schilder und die Bürger:innen (samt ihrer alten Ampelsteuerung) bleiben stehen.
func rebuild_traffic(graph: StreetGraph, plan: StreetPlanData) -> void:
	for c: Node in get_children():
		if c is TrafficLights or c == vehicles:
			remove_child(c)
			c.queue_free()
	# Noch nicht gebauter Erstaufbau der Autos entfällt, sonst gäbe es sie doppelt.
	_deferred = _deferred.filter(
		func(job: Callable) -> bool: return job.get_method() != &"_build_vehicles"
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_spread_rng = rng
	_build_traffic_lights(graph, plan)
	walks = GraphSidewalks.build(graph, traffic_layout)
	controller.crosswalks = walks.crosswalks
	_build_vehicles(graph, plan, rng)


func _release() -> void:
	_hold = 0


## Offene Arbeitsschritte (verschobener Aufbau, Ampelmodelle, Autos, Bürger:innen); 0 = fertig.
func pending_units() -> int:
	var cars := ceili(_spread_left / float(CARS_PER_STEP))
	var people := 0 if citizens == null else citizens.pending_units()
	return _deferred.size() + int(_lights_pending != null) + cars + people


## Was gerade aufgebaut wird (Ladebildschirm).
func step_name() -> String:
	if _spread_left > 0 or _lights_pending != null:
		return "Ampeln, Spurnetz und Verkehr"
	if citizens != null and citizens.is_spawning():
		return "Bürger:innen"
	return "Straßenmöbel und Schilder"


## Ein Arbeitsschritt sofort, auch wenn der Verkehr ruht (hinter dem Ladebildschirm).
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


## Restliche Autos nach einem Neubau verteilt auf mehrere Frames erzeugen.
func _process(_delta: float) -> void:
	if _hold > 0:
		_hold -= 1  # erst nach dem ersten Bild (oder nach 3 Frames ohne Zeichnen)
		return
	if not _deferred.is_empty():
		_deferred.pop_front().call()
	if _lights_pending != null:
		_build_pending_lights()
	if _spread_left <= 0 or vehicles == null or not vehicles.is_processing():
		return
	if not WorldLoadScreen.is_active():  # sonst nach dem Gelände durch den Lader (nicht doppelt)
		_spawn_cars()


## KI-Autos auf dem Spurnetz (S3.3); Zahl nach Verkehrsdichte.
func _build_vehicles(graph: StreetGraph, plan: StreetPlanData, rng: RandomNumberGenerator) -> void:
	lanes = LaneNet.build(graph, plan, traffic_layout, walks.crossings)
	router = LaneRouter.create(lanes, rng)
	vehicles = VehicleTraffic.new()
	vehicles.bodiless = server
	vehicles.name = "Vehicles"
	vehicles.road = road
	add_child(vehicles)
	var count := VehicleTraffic.target_count(
		_config().max_vehicles, Settings.data.graphics.traffic_density
	)
	var first := count if _spread_rng == null else count / 12
	if lanes.pieces.is_empty():
		first = 0
	_spread_left = 0 if lanes.pieces.is_empty() else count - first
	vehicles.spawn_lanes(first, router, controller, rng)
	var lights := VehicleLights.new()
	lights.name = "VehicleLights"
	vehicles.add_child(lights)
	lights.setup(vehicles)


## Ampelsteuerung und Ampelmodelle auf den signalisierten Knoten.
func _build_traffic_lights(graph: StreetGraph, plan: StreetPlanData) -> void:
	traffic_layout = GraphTrafficLayout.build(graph, plan)
	traffic_layout.block_spacing = BATCH_CELL
	controller = TrafficLightController.new()
	controller.name = "TrafficLightController"
	add_child(controller)
	controller.setup_layout(traffic_layout)
	if server:
		return  # Ampelmodelle nur fürs Bild; die Steuerung reicht
	var lights := TrafficLights.new()
	lights.name = "TrafficLights"
	add_child(lights)
	if _spread_rng != null:
		_lights_pending = lights  # Neubau im Bau-Modus: Ampelmodelle im nächsten Bild
	else:
		lights.build(controller)


## Bürger:innen auf dem Gehweg-Graphen (S3.5); Zahl nach Bevölkerungsdichte.
func _build_citizens(rng: RandomNumberGenerator) -> void:
	citizens = CitizenSpawner.new()
	citizens.bodiless = server
	citizens.name = "Citizens"
	add_child(citizens)
	var count := CitizenSpawner.target_count(
		_config().max_citizens, Settings.data.graphics.citizen_density
	)
	citizens.spawn_spread(count, walks.graph, controller, rng)


## Stadt-Einstellungen (Zahl der Autos und Bürger:innen; perf_driver setzt sie).
static func _config() -> CityConfig:
	return load(CONFIG) as CityConfig


## Hüllrechteck je Gebäude-Grundriss (xz).
static func building_rects(buildings: Array[GlbPlacement]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: GlbPlacement in buildings:
		if b.footprint.size() < 3:
			continue
		var r := Rect2(b.footprint[0], Vector2.ZERO)
		for q: Vector2 in b.footprint:
			r = r.expand(q)
		out.append(r)
	return out
