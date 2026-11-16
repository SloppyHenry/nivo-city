extends "res://tests/test_case.gd"
## Tests für RoadPath und RoadLoader: Geometrie, Spurpunkte, Autobahn-Split,
## Anzahl der Pfade aus der Weltkarte (2 Highway + 13 Country + 3 Track).

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.001


## Eine gerade Strecke von (0,0,0) nach (100,0,0) als Testweg.
func _straight(kind: RoadPath.Kind = RoadPath.Kind.COUNTRY) -> RoadPath:
	var path := RoadPath.new()
	path.kind = kind
	path.points = PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(100.0, 0.0, 0.0)])
	return path


## length/point_at/tangent_at auf einer geraden Strecke.
func test_length_point_tangent() -> void:
	var path := _straight()
	assert_almost_eq(path.length(), 100.0, EPS, "Länge.")
	assert_eq(path.point_at(0.0), Vector3(0.0, 0.0, 0.0), "Anfang.")
	assert_eq(path.point_at(100.0), Vector3(100.0, 0.0, 0.0), "Ende.")
	assert_almost_eq(path.point_at(50.0).x, 50.0, EPS, "Mitte x.")
	assert_almost_eq(path.point_at(150.0).x, 100.0, EPS, "s geklemmt.")
	assert_almost_eq(path.point_at(-5.0).x, 0.0, EPS, "s geklemmt negativ.")
	var tangent := path.tangent_at(50.0)
	assert_almost_eq(tangent.x, 1.0, EPS, "Tangente x.")
	assert_almost_eq(tangent.length(), 1.0, EPS, "Tangente ist Einheitsvektor.")


## lane 0 liegt rechts der Fahrtrichtung (Ostfahrt -> Süden = +z), lane -1 links.
func test_lane_point_right_hand_traffic() -> void:
	var path := _straight()
	var lane0 := path.lane_point(50.0, 0)
	var lane_neg := path.lane_point(50.0, -1)
	assert_almost_eq(lane0.x, 50.0, EPS, "Spurmitte x.")
	assert_true(lane0.z > 0.0, "lane 0 liegt nicht rechts (+z).")
	assert_true(lane_neg.z < 0.0, "lane -1 liegt nicht links (-z).")
	assert_almost_eq(
		lane0.z, RoadPath.half_width(RoadPath.Kind.COUNTRY) * 0.5, EPS, "lane-0-Abstand."
	)


## Tabelle: halbe Breiten und Geschwindigkeiten je Art.
func test_half_width_and_speed_table() -> void:
	assert_almost_eq(RoadPath.half_width(RoadPath.Kind.HIGHWAY), 7.5, EPS)
	assert_almost_eq(RoadPath.half_width(RoadPath.Kind.RAMP), 2.5, EPS)
	assert_almost_eq(RoadPath.half_width(RoadPath.Kind.COUNTRY), 3.5, EPS)
	assert_almost_eq(RoadPath.half_width(RoadPath.Kind.VILLAGE), 3.0, EPS)
	assert_almost_eq(RoadPath.half_width(RoadPath.Kind.TRACK), 1.6, EPS)
	assert_almost_eq(RoadPath.speed(RoadPath.Kind.HIGHWAY), 28.0, EPS)
	assert_almost_eq(RoadPath.speed(RoadPath.Kind.RAMP), 14.0, EPS)
	assert_almost_eq(RoadPath.speed(RoadPath.Kind.COUNTRY), 17.0, EPS)
	assert_almost_eq(RoadPath.speed(RoadPath.Kind.VILLAGE), 9.0, EPS)
	assert_almost_eq(RoadPath.speed(RoadPath.Kind.TRACK), 5.0, EPS)


## Der Loader macht aus der Karte 2 Highway + 13 Country + 3 Track = 18 Pfade;
## rail und cable bleiben weg, die zwei closed sind markiert.
func test_loader_counts_and_kinds() -> void:
	var data := WorldMapData.load_file(MAP_PATH)
	var paths := RoadLoader.from_map(data)
	assert_eq(paths.size(), 18, "Pfad-Zahl.")
	var counts := {}
	var closed_count := 0
	for path: RoadPath in paths:
		counts[path.kind] = int(counts.get(path.kind, 0)) + 1
		if path.closed:
			closed_count += 1
	assert_eq(int(counts.get(RoadPath.Kind.HIGHWAY, 0)), 2, "zwei Richtungsfahrbahnen.")
	assert_eq(int(counts.get(RoadPath.Kind.COUNTRY, 0)), 13, "11 road + 2 closed.")
	assert_eq(int(counts.get(RoadPath.Kind.TRACK, 0)), 3, "drei Feldwege.")
	assert_eq(closed_count, 2, "zwei gesperrte Straßen.")
	for path: RoadPath in paths:
		for point: Vector3 in path.points:
			# die um 5 m versetzten Autobahn-Ränder dürfen 5 m über ±5000 ragen
			assert_true(
				(
					absf(point.x) <= 5000.0 + RoadLoader.HIGHWAY_SPLIT
					and absf(point.z) <= 5000.0 + RoadLoader.HIGHWAY_SPLIT
				),
				"außerhalb ±5000+Split."
			)


## Die beiden Autobahn-Richtungen liegen 10 m auseinander und sind Einbahn.
func test_highway_split_ten_meters_apart() -> void:
	var data := WorldMapData.load_file(MAP_PATH)
	var paths := RoadLoader.from_map(data)
	var highways: Array[RoadPath] = []
	for path: RoadPath in paths:
		if path.kind == RoadPath.Kind.HIGHWAY:
			highways.append(path)
	assert_eq(highways.size(), 2, "zwei Highway-Pfade.")
	for path: RoadPath in highways:
		assert_true(path.one_way, "Autobahn ist Einbahn.")
	var a := highways[0]
	var b := highways[1]
	# Außenkurve ist etwas länger: Längen innerhalb 1 % gleich
	assert_true(
		absf(a.length() - b.length()) < a.length() * 0.01,
		"Längen weichen um mehr als 1 %% ab: %.1f vs %.1f." % [a.length(), b.length()]
	)
	# Punkt bei s=1000: Abstand der beiden Fahrbahnen ~10 m
	var pa := a.point_at(1000.0)
	# b läuft rückwärts: sein Punkt bei s=1000 liegt am anderen Ende des Segments
	var dist := pa.distance_to(b.point_at(b.length() - 1000.0))
	assert_almost_eq(dist, RoadLoader.HIGHWAY_SPLIT, 1.0, "Abstand der Richtungsfahrbahnen.")
