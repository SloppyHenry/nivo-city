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
	count: int, graph: RoadGraph, traffic: TrafficLightController, rng: RandomNumberGenerator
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


## Neue Stadt (E4 S3.3): bis zu [count] Autos auf zufälligen Spuren des
## [LaneNet], je mit Abstand [constant MIN_SPAWN_DISTANCE] zu den anderen.
func spawn_lanes(
	count: int, router: LaneRouter, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> void:
	for _i: int in count:
		var driver := LaneDriver.new()
		var fits := false
		for _try: int in SPAWN_TRIES:
			var lane := router.random_lane(rng)
			var start := rng.randf() * router.net.pieces[lane].length
			driver.setup_lane(router, traffic, rng, _next_id, lane, start)
			fits = _fits(driver)
			if fits:
				break
		if fits:
			add_driver(driver, VehicleParts.random_color(rng))


## Hängt ein Auto mit fertigem Fahrer an.
func add_driver(driver: VehicleDriver, color: Color) -> Vehicle:
	var vehicle := Vehicle.new()
	vehicle.name = "Vehicle%d" % _next_id
	add_child(vehicle)
	vehicle.setup(driver, color)
	vehicles.append(vehicle)
	_next_id += 1
	return vehicle


## Ist die Position dieses Fahrers weit genug von allen bisherigen Autos entfernt?
func _fits(driver: VehicleDriver) -> bool:
	var pos: Vector2 = driver.position()
	for other: Vehicle in vehicles:
		if pos.distance_to(other.driver.position()) < MIN_SPAWN_DISTANCE:
			return false
	return true


## Die Stufe je Auto; 0 ist die volle Stufe, darum genügt [resize].
var _levels: Array[int] = []
## Zähler der Frames seit dem letzten Update.
var _frame: int = 0


## Die Kennnummer von [vehicle] in [member vehicles]; -1 wenn nicht enthalten.
func _index_of(vehicle: Vehicle) -> int:
	for i: int in vehicles.size():
		if vehicles[i] == vehicle:
			return i
	return -1


## Die Frame-Positionen aller Autos, frisch gesammelt.
func _frame_positions() -> Array[Vector2]:
	var pos: Array[Vector2] = []
	for vehicle: Vehicle in vehicles:
		pos.append(vehicle.driver.position())
	return pos


## Die Frame-Blickrichtungen aller Autos, frisch gesammelt.
func _frame_headings() -> Array[Vector2]:
	var head: Array[Vector2] = []
	for vehicle: Vehicle in vehicles:
		head.append(vehicle.driver.heading())
	return head


## Die Lücke zum Vordermann von Auto [index] mit den Frame-Werten [pos] und [head].
func _gap_with(index: int, pos: Array[Vector2], head: Array[Vector2]) -> float:
	var best: float = NO_GAP
	for other: int in vehicles.size():
		if other == index:
			continue
		var gap: float = VehicleDriver.gap_to(pos[index], head[index], pos[other])
		if gap < best:
			best = gap
	if obstacle != null:
		var o: Vector2 = Vector2(obstacle.position.x, obstacle.position.z)
		var obstacle_gap: float = VehicleDriver.gap_to(pos[index], head[index], o)
		if obstacle_gap < best:
			best = obstacle_gap
	return best


## Die Kamera der Viewport oder null ohne Viewport.
func _camera() -> Camera3D:
	var vp: Viewport = get_viewport()
	return null if vp == null else vp.get_camera_3d()


## Stuft alle Autos nach der Entfernung zu [origin]; schlafende sind unsichtbar.
func _apply_activity(origin: Vector3) -> void:
	_levels.resize(vehicles.size())
	for i: int in vehicles.size():
		var lvl: int = ActivityLevel.level(origin.distance_to(vehicles[i].global_position))
		_levels[i] = lvl
		vehicles[i].visible = lvl != ActivityLevel.SLEEP


## Steuert alle Autos nach ihrer Aktivitätsstufe.
func _process(delta: float) -> void:
	var cam: Camera3D = _camera()
	if cam != null:
		_apply_activity(cam.global_position)
	step(delta)


## Fortschritt: zuerst die Frame-Werte aller Autos sammeln, dann jeder
## vorwärts; schlafende Autos überspringen, grobe nur jeder 4. Frame mit der
## vierfachen Zeit. Alle übrigen sehen die Positionen vor dem Fortschritt.
func step(delta: float) -> void:
	_levels.resize(vehicles.size())
	var pos: Array[Vector2] = _frame_positions()
	var head: Array[Vector2] = _frame_headings()
	var tick: bool = _frame % ActivityLevel.COARSE_EVERY == 0
	for i: int in vehicles.size():
		var lvl: int = _levels[i]
		if lvl == ActivityLevel.SLEEP or (lvl == ActivityLevel.COARSE and not tick):
			continue
		vehicles[i].advance(ActivityLevel.scaled_delta(lvl, delta), _gap_with(i, pos, head))
	_frame += 1


## Freier Stoßstangen-Abstand zum nächsten Hindernis vor diesem Auto: der
## kleinste Abstand über alle anderen Autos und das optionale Hindernis;
## [constant NO_GAP], wenn nichts vor dem Auto liegt. Die Frame-Werte werden
## je Aufruf neu gesammelt.
func lead_gap_of(vehicle: Vehicle) -> float:
	var index: int = _index_of(vehicle)
	if index < 0:
		return NO_GAP
	var pos: Array[Vector2] = _frame_positions()
	var head: Array[Vector2] = _frame_headings()
	return _gap_with(index, pos, head)


## Entfernt ein Auto aus der Stadt (z. B. wenn der Spieler es übernimmt).
func remove_vehicle(vehicle: Vehicle) -> void:
	vehicles.erase(vehicle)
	vehicle.queue_free()
