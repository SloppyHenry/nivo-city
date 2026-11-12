class_name VehicleTraffic
extends Node3D
## Erzeugt und steuert die KI-Autos der Stadt; berechnet für jedes Auto den
## Abstand zum Auto davor.

## Mindestabstand zweier Autos beim Spawnen in m.
const MIN_SPAWN_DISTANCE: float = 8.0
## Höchstzahl der Würfe pro Auto beim Spawnen.
const SPAWN_TRIES: int = 40
## Platzhalter für „kein Hindernis vor diesem Auto“.
const NO_GAP: float = INF

## Alle erzeugten Autos.
var vehicles: Array[Vehicle] = []
## Optionaler weiterer Verkehrsteilnehmer (z. B. das Spielerauto): seine
## xz-Position zählt für alle Autos als Hindernis.
var obstacle: Node3D = null
## Die nächste Fahrzeug-Kennnummer.
var _next_id: int = 0


## Zielanzahl aus maximaler Anzahl und Dichte (0..1).
static func target_count(max_vehicles: int, density: float) -> int:
	return roundi(max_vehicles * clampf(density, 0.0, 1.0))


## Erzeugt bis zu [count] Autos: je bis [constant SPAWN_TRIES] Würfe, bis die
## Position mindestens [constant MIN_SPAWN_DISTANCE] von allen bisherigen
## Autos entfernt ist; ohne passenden Platz wird das Auto weggelassen.
func spawn(
	count: int, graph: RoadGraph, traffic: TrafficLightController,
	rng: RandomNumberGenerator
) -> void:
	for _i: int in count:
		var driver := VehicleDriver.new()
		var fits: bool = false
		for _try: int in SPAWN_TRIES:
			driver.setup(graph, traffic, rng, _next_id)
			fits = _fits(driver)
			if fits:
				break
		if not fits:
			continue
		var vehicle := Vehicle.new()
		vehicle.name = "Vehicle%d" % _next_id
		add_child(vehicle)
		vehicle.setup(driver, VehicleParts.random_color(rng))
		vehicles.append(vehicle)
		_next_id += 1


## Ist die Position dieses Fahrers weit genug von allen bisherigen Autos entfernt?
func _fits(driver: VehicleDriver) -> bool:
	var pos: Vector2 = driver.position()
	for other: Vehicle in vehicles:
		if pos.distance_to(other.driver.position()) < MIN_SPAWN_DISTANCE:
			return false
	return true


## Steuert alle Autos mit der Framezeit.
func _process(delta: float) -> void:
	step(delta)


## Fortschritt: für jedes Auto die Lücke zum Vordermann, dann vorwärts.
func step(delta: float) -> void:
	for vehicle: Vehicle in vehicles:
		vehicle.advance(delta, lead_gap_of(vehicle))


## Freier Stoßstangen-Abstand zum nächsten Hindernis vor diesem Auto: der
## kleinste Abstand über alle anderen Autos und das optionale Hindernis;
## [constant NO_GAP], wenn nichts vor dem Auto liegt.
func lead_gap_of(vehicle: Vehicle) -> float:
	var pos: Vector2 = vehicle.driver.position()
	var heading: Vector2 = vehicle.driver.heading()
	var best: float = NO_GAP
	for other: Vehicle in vehicles:
		if other == vehicle:
			continue
		var gap: float = VehicleDriver.gap_to(pos, heading, other.driver.position())
		if gap < best:
			best = gap
	if obstacle != null:
		var o: Vector2 = Vector2(obstacle.position.x, obstacle.position.z)
		var obstacle_gap: float = VehicleDriver.gap_to(pos, heading, o)
		if obstacle_gap < best:
			best = obstacle_gap
	return best


## Entfernt ein Auto aus der Stadt (z. B. wenn der Spieler es übernimmt).
func remove_vehicle(vehicle: Vehicle) -> void:
	vehicles.erase(vehicle)
	vehicle.queue_free()
