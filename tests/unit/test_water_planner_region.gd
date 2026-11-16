extends "res://tests/test_case.gd"
## Tests für WaterPlannerRegion: Flussbänder mit Uferstreifen, Seen-Polygone,
## Schleierfall-Fläche, Gischt und die 200 Proben (kein Wasser unter Gelände).

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.001

var _data: WorldMapData = null
var _field: HeightField = null


## Weltkarte und Höhenfeld laden (einmalig, nur gelesen).
func before_each() -> void:
	if _data == null:
		_data = WorldMapData.load_file(MAP_PATH)
		_field = HeightField.load_file()
	assert_true(_data != null and _field != null, "Kartendaten fehlen.")


## Das Segmente-Paar zählt: Flussbänder ohne Fallstrecken ergeben je Strecke
## 6 Wasser-Eckpunkte und 12 Ufer-Eckpunkte.
func test_river_ribbon_counts_and_colors() -> void:
	var plan := WaterPlannerRegion.plan(_data, _field)
	var segments := 0
	var fall_segments := 0
	for river: WorldMapTypes.River in _data.rivers:
		for i: int in range(river.points.size() - 1):
			var a := river.points[i]
			var b := river.points[i + 1]
			if WaterPlannerRegion.is_fall_segment(a.y, b.y):
				fall_segments += 1
			else:
				segments += 1
	assert_true(fall_segments > 0, "keine Fallstrecke erkannt.")
	assert_eq(plan.water.verts.size(), 6 * segments, "Wasser-Eckpunkte je Strecke.")
	assert_eq(plan.banks.verts.size(), 12 * segments, "Ufer-Eckpunkte je Strecke.")
	for color: Color in plan.water.colors:
		assert_eq(color, NeonPalette.WATER, "Wasserfarbe ist nicht WATER.")
	for color: Color in plan.banks.colors:
		assert_eq(color, NeonPalette.SAND, "Uferfarbe ist nicht SAND.")


## Die Vela-Breite aus dem JSON begrenzt das Band; der Uferstreifen ist 1 m breit.
func test_river_band_respects_width() -> void:
	var vela: WorldMapTypes.River = _data.rivers[0]
	assert_eq(vela.id, &"vela")
	var single := WorldMapData.new()
	single.rivers = [vela]
	var plan := WaterPlannerRegion.plan(single, _field)
	var half_water := vela.width * 0.5 - WaterPlannerRegion.BANK
	var worst_water := -1.0
	var worst_bank := -1.0
	for i: int in range(plan.water.verts.size()):
		var d := _dist_to_polyline(plan.water.verts[i], vela.points)
		worst_water = maxf(worst_water, d)
	for i: int in range(plan.banks.verts.size()):
		var d := _dist_to_polyline(plan.banks.verts[i], vela.points)
		worst_bank = maxf(worst_bank, d)
	assert_true(
		worst_water <= half_water + EPS,
		"Wasser reicht weiter als halbe Breite minus Ufer: %.2f." % worst_water
	)
	assert_true(
		worst_bank <= vela.width * 0.5 + EPS,
		"Ufer reicht weiter als halbe Breite: %.2f." % worst_bank
	)


## Seen: triangulierte Polygone auf Pegelhöhe; der Kühlsee liegt grün separat.
func test_lakes_triangulated_and_toxic_green() -> void:
	var plan := WaterPlannerRegion.plan(_data, _field)
	var total := 0
	var toxic_expected := 0
	for lake: WorldMapTypes.Lake in _data.lakes:
		total += 3 * (lake.polygon.size() - 2)
		if lake.toxic:
			toxic_expected = 3 * (lake.polygon.size() - 2)
	assert_eq(plan.lakes.verts.size() + plan.toxic.verts.size(), total, "Dreieck-Zahl der Seen.")
	assert_eq(plan.toxic.verts.size(), toxic_expected, "Dreieck-Zahl des Kühlsees.")
	for color: Color in plan.toxic.colors:
		assert_eq(color, NeonPalette.WATER_TOXIC, "Kühlsee ist nicht grün.")
	for color: Color in plan.lakes.colors:
		assert_eq(color, NeonPalette.WATER, "Seefarbe ist nicht WATER.")
	for i: int in range(plan.toxic.verts.size()):
		var want := 170.0 - HeightField.DATUM + WaterPlannerRegion.LAKE_LIFT
		assert_almost_eq(plan.toxic.verts[i].y, want, EPS, "Kühlsee-Pegel.")


## Die Fallfläche steht senkrecht am Fall-Punkt, von Ober- bis Unterkante.
func test_fall_sheet_is_vertical() -> void:
	var plan := WaterPlannerRegion.plan(_data, _field)
	var fall := _data.waterfall
	assert_eq(plan.fall.verts.size(), 12, "Fallfläche hat nicht 4 Dreiecke.")
	var min_y := 1e9
	var max_y := -1e9
	for vert: Vector3 in plan.fall.verts:
		min_y = minf(min_y, vert.y)
		max_y = maxf(max_y, vert.y)
	assert_almost_eq(min_y, fall.bottom - HeightField.DATUM, EPS, "Unterkante des Falls.")
	var brink := WaterPlannerRegion.water_y(_field, 290.0, fall.pos.x, fall.pos.y)
	var want_top := maxf(fall.top - HeightField.DATUM, brink)
	assert_almost_eq(max_y, want_top, EPS, "Oberkante des Falls.")
	var ctx: Array = WaterPlannerRegion.fall_river_point(_data)
	var river: WorldMapTypes.River = ctx[0]
	var i: int = ctx[1]
	var next := river.points[mini(i + 1, river.points.size() - 1)]
	var flow := (
		(Vector2(next.x, next.z) - Vector2(river.points[i].x, river.points[i].z)).normalized()
	)
	var perp := Vector2(-flow.y, flow.x)
	for vert: Vector3 in plan.fall.verts:
		var rel := Vector2(vert.x - fall.pos.x, vert.z - fall.pos.y)
		var across := absf(rel.dot(perp))
		assert_true(across <= river.width * 0.5 + EPS, "Fall ragt über die Breite hinaus.")
		var along := absf(rel.x * flow.x + rel.y * flow.y)
		assert_true(along <= EPS, "Fall-Punkt liegt nicht auf der Fall-Linie.")


## Mindestens 200 Proben: Wasser liegt überall über dem Gelände (Seen strikt
## auf Pegel, Flüsse mit Mindesttiefe; die Klemmen greift nur an Bachquellen).
func test_no_water_under_terrain_at_200_samples() -> void:
	var samples := WaterPlannerRegion.sample_points(_data)
	assert_true(samples.size() >= 200, "zu wenige Proben: %d." % samples.size())
	var river_samples := WaterPlannerRegion.river_samples(_data)
	var clamped := 0
	for s: Vector3 in river_samples:
		var ground := _field.world_y(s.x, s.z)
		var water := WaterPlannerRegion.water_y(_field, s.y, s.x, s.z)
		assert_true(water > ground + 0.0001, "Wasser unter Gelände bei (%.0f, %.0f)." % [s.x, s.z])
		if s.y - HeightField.DATUM <= ground + WaterPlannerRegion.MIN_DEPTH:
			clamped += 1
	for s: Vector3 in WaterPlannerRegion.lake_samples(_data):
		var ground := _field.world_y(s.x, s.z)
		var water := s.y - HeightField.DATUM + WaterPlannerRegion.LAKE_LIFT
		assert_true(
			water > ground + 0.001, "Seewasser unter Gelände bei (%.0f, %.0f)." % [s.x, s.z]
		)
	assert_true(clamped > 0, "Mindesttiefe wurde nie gebraucht.")
	assert_true(
		clamped < river_samples.size() / 2,
		"Mindesttiefe greift bei der Mehrheit: %d von %d." % [clamped, river_samples.size()]
	)


## Die Gischt-Kisten sind mit festem Seed reproduzierbar und liegen am Fuß.
func test_foam_deterministic_at_foot() -> void:
	var fall := _data.waterfall
	var flow := Vector2(0.9, 0.44).normalized()
	var a := WaterPlannerRegion.foam_boxes(fall, 40.0, flow)
	var b := WaterPlannerRegion.foam_boxes(fall, 40.0, flow)
	assert_eq(a.size(), WaterPlannerRegion.FOAM_COUNT, "Gischt-Anzahl.")
	assert_eq(a, b, "Gischt ist nicht reproduzierbar.")
	for box: AABB in a:
		var center := box.get_center()
		var dist := Vector2(center.x - fall.pos.x, center.z - fall.pos.y).length()
		assert_true(
			dist <= 40.0 * 0.5 + WaterPlannerRegion.FOAM_SPREAD + 2.0, "Gischt zu weit weg."
		)
		assert_true(
			(
				center.y >= fall.bottom - HeightField.DATUM - EPS
				and center.y <= fall.bottom - HeightField.DATUM + 1.0
			),
			"Gischt schwebt oder taucht unter: %.2f." % center.y
		)


## Kleinster Abstand eines Punktes zur Fluss-Mittellinie.
func _dist_to_polyline(point: Vector3, points: PackedVector3Array) -> float:
	var best := 1e9
	var p := Vector2(point.x, point.z)
	for i: int in range(points.size() - 1):
		var a := Vector2(points[i].x, points[i].z)
		var b := Vector2(points[i + 1].x, points[i + 1].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return best
