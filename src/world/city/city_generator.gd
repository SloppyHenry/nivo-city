class_name CityGenerator
extends Node3D
## Erzeugt die Stadt aus einer [CityConfig]: gleicher Seed ergibt die gleiche
## Stadt.
##
## Straßennetz, Hochhäuser, Laternen und Neonschilder; weitere Requisiten folgen in späteren Phasen.

signal city_built(network: RoadNetwork)

const DEFAULT_CONFIG: String = "res://resources/config/city_config_default.tres"

## Fächer je Chunk-Gruppe; grobe Gruppen halten die Draw Calls niedrig.
const CELLS_PER_CHUNK := 2

@export var config: CityConfig

var network: RoadNetwork
var zone_map: ZoneMap
var buildings: Array[BuildingSpec] = []
var chunks: Array[ZoneChunk] = []
var streamer: ZoneStreamer
var traffic: TrafficLightController
var citizens: CitizenSpawner
var vehicles: VehicleTraffic
var road_graph: RoadGraph
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Baut die Stadt sofort, sobald der Knoten im Baum ist.
func _ready() -> void:
	generate()


## Erzeugt Straßennetz und Gebäude und meldet es nach dem Bau per Signal.
func generate() -> void:
	if config == null:
		config = load(DEFAULT_CONFIG) as CityConfig
	if config == null:
		push_error("CityConfig fehlt: %s" % DEFAULT_CONFIG)
		return
	_rng.seed = config.seed
	zone_map = ZonePlanner.plan(config, _zone_rng())
	network = RoadNetwork.build(config, zone_map)
	var roads := RoadBuilder.new()
	roads.name = "Roads"
	add_child(roads)
	roads.build(network, _rng)
	WaterProps.build_river(self, config, network.road_lines_x)
	buildings = BuildingPlanner.plan(network.building_lots, _rng, zone_map)
	var factory := BuildingFactory.new()
	factory.name = "Buildings"
	add_child(factory)
	factory.build(buildings, config.block_spacing)
	var lamps := StreetLamps.new()
	lamps.name = "StreetLamps"
	add_child(lamps)
	lamps.build(network)
	var signs := NeonSigns.new()
	signs.name = "NeonSigns"
	add_child(signs)
	signs.build(SignPlanner.plan(buildings, network.building_lots, _rng), config.block_spacing)
	_build_zones(lamps.budget)
	_build_traffic(network)
	var walk := SidewalkGraph.build(network)
	_build_furniture(network, lamps, walk)
	_build_trees(network, walk, lamps.layout, lamps.budget)
	_build_plants(network)
	_build_citizens(network)
	_build_vehicles(network)
	city_built.emit(network)


## Ampelsteuerung und Ampelmodelle: Der Controller schaltet die Phasen,
## TrafficLights zeichnet die Ampeln und setzt die Lampen um.
func _build_traffic(network: RoadNetwork) -> void:
	var controller := TrafficLightController.new()
	controller.name = "TrafficLightController"
	add_child(controller)
	controller.setup(network)
	traffic = controller
	var lights := TrafficLights.new()
	lights.name = "TrafficLights"
	add_child(lights)
	lights.build(controller)


## Straßenmöbel entlang der Gehwege (A1.3): Bauplan + GLB-Batches.
func _build_furniture(net: RoadNetwork, lamps: StreetLamps, walk: SidewalkGraph) -> void:
	var furniture := StreetFurniture.new()
	furniture.name = "StreetFurniture"
	add_child(furniture)
	furniture.build(net, walk, lamps.layout, traffic.layout, _rng)


## GLB-Bäume: Straßenbäume im Kern, Park- und Randbäume je Zone (A2.2).
func _build_trees(
	net: RoadNetwork, walk: SidewalkGraph, lamp_layout: LampLayout, budget: LightBudget
) -> void:
	var trees := TreeProps.new()
	trees.name = "Trees"
	add_child(trees)
	trees.build(net, walk, lamp_layout.positions, budget, _rng)


## GLB-Pflanzen: Hecken, Rasen, Büschel, Beete, Büsche (A2.3).
func _build_plants(net: RoadNetwork) -> void:
	var plants := PlantProps.new()
	plants.name = "Plants"
	add_child(plants)
	plants.build(net, _rng)


## Bürger:innen auf den Gehwegen; die Zahl folgt der Bevölkerungsdichte.
func _build_citizens(net: RoadNetwork) -> void:
	var spawner := CitizenSpawner.new()
	spawner.name = "Citizens"
	add_child(spawner)
	var count: int = CitizenSpawner.target_count(
		config.max_citizens, Settings.data.graphics.citizen_density
	)
	spawner.spawn(count, SidewalkGraph.build(net), traffic, _rng)
	citizens = spawner


## KI-Autos auf den Fahrbahnen; die Zahl folgt der Verkehrsdichte.
func _build_vehicles(net: RoadNetwork) -> void:
	road_graph = RoadGraph.build(net)
	var traffic_node := VehicleTraffic.new()
	traffic_node.name = "Vehicles"
	add_child(traffic_node)
	var count: int = VehicleTraffic.target_count(
		config.max_vehicles, Settings.data.graphics.traffic_density
	)
	traffic_node.spawn(count, road_graph, traffic, _rng)
	vehicles = traffic_node
	var lights := VehicleLights.new()
	lights.name = "VehicleLights"
	traffic_node.add_child(lights)
	lights.setup(traffic_node)


## Zonen-Chunks als Kinder des Generators; Vorstadt, Industrie und Land werden
## bebaut, der Streamer blendet ferne Chunks aus. Laternenquellen melden sie an
## das Lichtbudget. Der Horizont-Chunk bleibt immer sichtbar.
func _build_zones(budget: LightBudget) -> void:
	chunks = ZoneChunk.build_groups(zone_map, CELLS_PER_CHUNK)
	for chunk: ZoneChunk in chunks:
		chunk.name = "Zone_%d_%d" % [int(chunk.zone), chunk.cell_index]
		add_child(chunk)
	SuburbProps.build(chunks, zone_map, _rng)
	IndustryProps.build(chunks, zone_map, _rng)
	WaterProps.build(chunks, zone_map, _rng)
	ParkProps.build(chunks, zone_map, _rng)
	RuralProps.build(chunks, zone_map, _rng, budget)
	var horizon := HorizonProps.build(self, config, _rng)
	chunks.append(horizon)
	streamer = ZoneStreamer.new()
	streamer.name = "ZoneStreamer"
	add_child(streamer)
	streamer.setup(chunks)


## eigener Zufallsgeber fuer die Zonenkarte (Seed aus der Konfiguration).
func _zone_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.zone_seed
	return rng
