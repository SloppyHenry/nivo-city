extends "res://tests/test_case.gd"
## Tests für LampLayout und LightBudget.nearest.

## Laterne mit Abstand zur Fahrbahnmitte.
const SIDE: float = LampLayout.SIDE_OFFSET
## Mindestabstand zur Kreuzung (unterhalb der Freigabe von 13 m).
const CLEARANCE: float = 12.9
## Toleranz beim Vergleich der Seitenlage.
const EPS: float = 0.001


## Vollständiges Layout aus dem Standard-Stadtnetz.
func _layout() -> LampLayout:
	return LampLayout.build(RoadNetwork.build(CityConfig.new()))


## Das Standardnetz liefert genug Laternen für die ganze Stadt.
func test_layout_has_lamps() -> void:
	var layout: LampLayout = _layout()
	assert_true(layout.count() > 40, "Genügend Laternen erwartet.")


## Kein Mast liegt in der Kreuzungsfläche.
func test_lamps_keep_clear_of_intersections() -> void:
	var layout: LampLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	for pos: Vector3 in layout.positions:
		for p: Vector2 in net.intersections:
			var d: float = Vector2(pos.x, pos.z).distance_to(p)
			assert_true(d >= CLEARANCE, "Laterne zu nah an der Kreuzung.")


## Jeder Mast sitzt seitlich der Straßenmittellinie.
func test_lamps_sit_beside_road() -> void:
	var layout: LampLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	for pos: Vector3 in layout.positions:
		var on_x_line: bool = false
		for x: float in net.road_lines_x:
			if absf(absf(pos.x - x) - SIDE) < EPS:
				on_x_line = true
		var on_z_line: bool = false
		for z: float in net.road_lines_z:
			if absf(absf(pos.z - z) - SIDE) < EPS:
				on_z_line = true
		assert_true(on_x_line or on_z_line, "Laterne fehlt seitlich der Straße.")


## Warme und kühle Laternen wechseln sich ab; Arrays sind gleich lang.
func test_colors_alternate() -> void:
	var layout: LampLayout = _layout()
	assert_eq(layout.colors[0], NeonPalette.LAMP_WARM, "Erste Laterne warm.")
	assert_eq(layout.colors[1], NeonPalette.LAMP_COOL, "Zweite Laterne kühl.")
	assert_eq(layout.warm.size(), layout.count(), "Farben und Masten gleich viele.")


## Die kameranächsten Indizes werden aufsteigend geliefert.
func test_nearest_orders_by_distance() -> void:
	var points: Array[Vector3] = [Vector3(10, 0, 0), Vector3(1, 0, 0), Vector3(5, 0, 0)]
	var result: PackedInt32Array = LightBudget.nearest(points, Vector3.ZERO, 2)
	assert_eq(result.size(), 2, "Zwei Indizes erwartet.")
	assert_eq(result[0], 1, "Index 1 ist am nächsten.")
	assert_eq(result[1], 2, "Index 2 ist der zweitnächste.")


## Ist das Budget größer als die Punkte, werden alle geliefert.
func test_nearest_count_larger_than_points() -> void:
	var points: Array[Vector3] = [Vector3(10, 0, 0), Vector3(1, 0, 0), Vector3(5, 0, 0)]
	var result: PackedInt32Array = LightBudget.nearest(points, Vector3.ZERO, 10)
	assert_eq(result.size(), 3, "Alle drei Indizes.")


## Das Budget stimmt mit den Optionen überein.
func test_budget_for_matches_options() -> void:
	for q: int in SettingsOptions.QUALITY_VALUES:
		assert_eq(
			LightBudget.budget_for(q),
			int(SettingsOptions.LIGHT_BUDGET[q]),
			"Budget für Qualität %d" % q
		)


## Art und Ausleger-Richtung je Laterne: Arrays gleich lang, der Ausleger
## zeigt zur Straßenmittellinie (A1.2).
func test_kinds_and_facings() -> void:
	var layout: LampLayout = _layout()
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	assert_eq(layout.kinds.size(), layout.count(), "Art je Laterne")
	assert_eq(layout.facings.size(), layout.count(), "Richtung je Laterne")
	for i: int in layout.count():
		var pos: Vector3 = layout.positions[i]
		var f: Vector3 = layout.facings[i]
		assert_almost_eq(f.length(), 1.0, EPS, "Richtung ist ein Einheitsvektor")
		assert_almost_eq(f.y, 0.0, EPS, "Richtung liegt in der Ebene")
		var toward_road := false
		for x: float in net.road_lines_x:
			if absf(absf(pos.x - x) - SIDE) < EPS:
				toward_road = signf(pos.x - x) == -signf(f.x)
		for z: float in net.road_lines_z:
			if absf(absf(pos.z - z) - SIDE) < EPS:
				toward_road = toward_road or signf(pos.z - z) == -signf(f.z)
		assert_true(toward_road, "Ausleger zeigt zur Fahrbahnmitte")


## Die Art folgt der Zone des Mastfußes: Kern = Doppellaterne, Vorort =
## alte Laterne (A1.2).
func test_kind_follows_zone() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var net := RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))
	var layout := LampLayout.build(net)
	for i: int in layout.count():
		var pos: Vector3 = layout.positions[i]
		var zone: int = net.zones.zone_at(Vector2(pos.x, pos.z))
		var expected: int = LampLayout.Kind.STANDARD
		if zone == ZoneMap.Zone.DOWNTOWN:
			expected = LampLayout.Kind.DOUBLE
		elif zone == ZoneMap.Zone.SUBURB or zone == ZoneMap.Zone.PARK:
			expected = LampLayout.Kind.OLD
		assert_eq(layout.kinds[i], expected, "Art zur Zone %d" % zone)


## Auf der Zone-Karte gibt es Laternen nur in Siedlungsgebieten.
func test_lamps_only_in_settlement() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var net := RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))
	var layout := LampLayout.build(net)
	var plain := LampLayout.build(RoadNetwork.build(cfg))
	assert_true(layout.count() > 0, "Die Stadt hat Laternen.")
	assert_true(layout.count() < plain.count(), "Landstraßen bleiben ohne Laternen.")
	for pos: Vector3 in layout.positions:
		assert_true(net.settlement_at(Vector2(pos.x, pos.z)), "Laterne auf dem Land.")
