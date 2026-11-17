extends "res://tests/test_case.gd"
## Tests für TrafficLayout.

## Toleranz für Positionen und Ausrichtungen.
const EPS: float = 0.001
## Schwelle, ab der eine Richtung als Nord-Süd-Achse gilt.
const HALF: float = 0.5
## Fahrzeugampeln je Kreuzung (eine je Fahrtrichtung).
const PER_VEHICLE: int = 4
## Fußgängerampeln je Kreuzung (zwei je Überweg, zwei Überwege).
const PER_PED: int = 8


## Vollständiges Layout aus dem Standard-Stadtnetz.
func _layout() -> TrafficLayout:
	return TrafficLayout.build(RoadNetwork.build(CityConfig.new()))


## Die Anzahl der Ampeln stimmt mit der Zahl der Kreuzungen überein.
func test_counts() -> void:
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	var layout: TrafficLayout = TrafficLayout.build(net)
	var crossings: int = net.intersections.size()
	assert_eq(crossings, 9, "Standardnetz hat 9 Kreuzungen.")
	assert_eq(layout.vehicle_count(), crossings * PER_VEHICLE, "4 Fahrzeugampeln je Kreuzung")
	assert_eq(layout.ped_count(), crossings * PER_PED, "8 Fußgängerampeln je Kreuzung")


## Rechts liegt links in der Welt, weil (0,0,1) in +z zeigt.
func test_right_of() -> void:
	assert_true(
		TrafficLayout.right_of(Vector3(0, 0, 1)).is_equal_approx(Vector3(-1, 0, 0)),
		"Rechts von (0,0,1) ist (-1,0,0)"
	)


## Der Mast steht vor der Haltelinie und rechts der Fahrbahnmitte.
func test_vehicle_pole_position() -> void:
	var layout: TrafficLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	var c := Vector3(net.intersections[0].x, 0.0, net.intersections[0].y)
	var dir: Vector3 = layout.vehicle_dirs[0]
	var pos: Vector3 = layout.vehicle_positions[0]
	var back: float = -(pos - c).dot(dir)
	var side: float = (pos - c).dot(TrafficLayout.right_of(dir))
	assert_almost_eq(back, 8.0, EPS, "Mast hinter der Haltelinie")
	assert_almost_eq(side, 4.45, EPS, "Mast rechts der Mitte")


## Die Achse der Fahrzeugampeln folgt der Fahrtrichtung.
func test_vehicle_axes() -> void:
	var layout: TrafficLayout = _layout()
	for k: int in layout.vehicle_positions.size():
		var is_ns: bool = absf(layout.vehicle_dirs[k].z) > HALF
		var expected: int = RoadNetwork.Axis.NS if is_ns else RoadNetwork.Axis.EW
		assert_eq(layout.vehicle_axes[k], expected, "Achse zur Fahrtrichtung")


## Die Fußgängersignale leuchten waagerecht und zur Kreuzungsmittellinie hin.
func test_ped_lights_face_across() -> void:
	var layout: TrafficLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	for k: int in layout.ped_positions.size():
		var facing: Vector3 = layout.ped_facings[k]
		var pos: Vector3 = layout.ped_positions[k]
		var c2: Vector2 = net.intersections[layout.ped_intersections[k]]
		var c := Vector3(c2.x, 0.0, c2.y)
		assert_almost_eq(facing.length(), 1.0, EPS, "Facing ist ein Einheitsvektor")
		assert_eq(facing.y, 0.0, "Facing zeigt waagerecht")
		if layout.ped_road_axes[k] == RoadNetwork.Axis.NS:
			assert_eq(signf(facing.x), -signf(pos.x - c.x), "NS: zur Mittellinie")
		else:
			assert_eq(signf(facing.z), -signf(pos.z - c.z), "EW: zur Mittellinie")


## Auf der Zone-Karte: Fußgängerampeln nur in Siedlungsgebieten; Fahrzeug-
## ampeln bleiben über alles. Die Fußgängerzahl folgt den markierten Kreuzungen.
func test_ped_lights_only_in_settlement() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var net := RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))
	var layout := TrafficLayout.build(net)
	var marked := 0
	for i: int in net.intersections.size():
		if net.has_pedestrian_crossings(i):
			marked += 1
	assert_true(marked > 0, "Es gibt Siedlungs-Kreuzungen.")
	assert_eq(marked, net.intersections.size(), "Alle Kreuzungen sind Siedlung.")
	assert_eq(layout.ped_count(), marked * PER_PED, "Fußgängerampeln nur markiert.")
	assert_eq(
		layout.vehicle_count(), net.intersections.size() * PER_VEHICLE, "Fahrzeugampeln überall."
	)
	for k: int in layout.ped_positions.size():
		var i: int = layout.ped_intersections[k]
		assert_true(net.has_pedestrian_crossings(i), "Fußgängerampel an Landkreuzung.")
		assert_true(net.settlement_at(net.intersections[i]), "Fußgängerampel auf dem Land.")


## Die Fußgängerampeln stehen seitlich der Fahrbahn an den Überwegen.
func test_ped_lights_beside_road() -> void:
	var layout: TrafficLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	for k: int in layout.ped_positions.size():
		var pos: Vector3 = layout.ped_positions[k]
		var c2: Vector2 = net.intersections[layout.ped_intersections[k]]
		if layout.ped_road_axes[k] == RoadNetwork.Axis.NS:
			assert_true(absf(absf(pos.x - c2.x) - 4.45) < EPS, "NS-Überweg seitlich")
		else:
			assert_true(absf(absf(pos.z - c2.y) - 4.45) < EPS, "EW-Überweg seitlich")
