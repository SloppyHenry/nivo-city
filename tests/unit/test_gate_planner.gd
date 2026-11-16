extends "res://tests/test_case.gd"
## Tests für GatePlanner: Enden nahe dem Raster snappen auf Rasterkante/Straße,
## Enden in Bezirken bekommen eine Drehschleife, alle übrigen bleiben unberührt.

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.001

var _data: WorldMapData = null


## Karte laden (einmalig).
func before_each() -> void:
	if _data == null:
		_data = WorldMapData.load_file(MAP_PATH)
	assert_true(_data != null, "Kartendaten fehlen.")


## Snap-Geometrie: innen auf nächste Straßenlinie, außen auf nächste Kante.
func test_snap_to_grid() -> void:
	var rect := Rect2(-452.0, -452.0, 904.0, 904.0)
	# innen: (150, -450) -> horizontale Straße z = -452
	var inside := GatePlanner.snap_to_grid(Vector2(150.0, -450.0), rect)
	assert_almost_eq(inside.y, -452.0, EPS, "innen snapped auf z=-452.")
	# außen ost: (600, -500) -> Kante x=452, z auf Straße gerundet (-500 -> -484)
	var east := GatePlanner.snap_to_grid(Vector2(600.0, -500.0), rect)
	assert_almost_eq(east.x, 452.0, EPS, "Ostkante.")
	assert_almost_eq(fmod(east.y + 452.0, GatePlanner.SPACING), 0.0, 0.01, "z auf Straßenraster.")
	# außen süd: (100, 600) -> Kante z=452
	var south := GatePlanner.snap_to_grid(Vector2(100.0, 600.0), rect)
	assert_almost_eq(south.y, 452.0, EPS, "Südkante.")


## Rect-Distanz: innen 0, außen der Abstand zur Kante.
func test_rect_distance() -> void:
	var rect := Rect2(-452.0, -452.0, 904.0, 904.0)
	assert_almost_eq(GatePlanner.rect_distance(rect, Vector2(0.0, 0.0)), 0.0, EPS, "innen.")
	assert_almost_eq(GatePlanner.rect_distance(rect, Vector2(600.0, 0.0)), 148.0, EPS, "Osten.")
	var corner := Vector2(148.0, 108.0).length()
	assert_almost_eq(GatePlanner.rect_distance(rect, Vector2(600.0, -560.0)), corner, EPS, "Ecke.")


## Auf der Karte: jedes Ende nahe dem Raster snapped, jedes in einem Bezirk
## (außer Mitte) bekommt eine Schleife; der Rest bleibt unberührt.
func test_every_end_snapped_loop_or_free() -> void:
	var paths := RoadLoader.from_map(_data)
	var gates := GatePlanner.apply(paths, _data)
	assert_eq(gates.size(), paths.size() * 2, "ein Gate je Wegende.")
	var rect := Rect2(-452.0, -452.0, 904.0, 904.0)
	var snapped := 0
	var loops := 0
	for gate: GatePlanner.Gate in gates:
		var p := gate.point
		var d := GatePlanner.rect_distance(rect, p)
		if d <= GatePlanner.SNAP_DIST + EPS:
			assert_true(gate.snapped, "nah am Raster nicht gesnapped.")
			# Torpunkt liegt auf einer Kante oder einer Straßenlinie
			var on_edge := absf(absf(p.x) - 452.0) < EPS or absf(absf(p.y) - 452.0) < EPS
			var on_street := (
				fmod(p.x + 452.0, GatePlanner.SPACING) < 0.01
				or fmod(p.y + 452.0, GatePlanner.SPACING) < 0.01
			)
			assert_true(on_edge or on_street, "Torpunkt nicht auf Kante/Straße: %s." % p)
			snapped += 1
		elif gate.loop:
			loops += 1
			assert_true(gate.path.points.size() > 3, "Schleife hat keine Punkte.")
		else:
			assert_true(d > GatePlanner.SNAP_DIST, "unbehandeltes Ende nahe am Raster.")
	assert_true(snapped > 0, "kein Tor gesnapped.")
	print("snapped=", snapped, " loops=", loops)


## Synthetisch: Ende in einem Bezirk ohne Straßen bekommt eine Drehschleife.
func test_loop_in_district() -> void:
	var data := WorldMapData.new()
	var district := WorldMapTypes.District.new()
	district.name = &"Testbezirk"
	district.kind = &"housing"
	district.polygon = PackedVector2Array(
		[
			Vector2(900.0, 900.0),
			Vector2(1300.0, 900.0),
			Vector2(1300.0, 1300.0),
			Vector2(900.0, 1300.0)
		]
	)
	data.districts = [district]
	var path := RoadPath.new()
	path.kind = RoadPath.Kind.COUNTRY
	path.points = PackedVector3Array(
		[
			Vector3(1500.0, 300.0, 1100.0),
			Vector3(1200.0, 300.0, 1100.0),
			Vector3(1000.0, 300.0, 1000.0)
		]
	)
	var gates := GatePlanner.apply([path], data)
	var end_gate: GatePlanner.Gate = gates[1]
	assert_true(end_gate.loop, "Ende im Bezirk bekam keine Schleife.")
	assert_true(path.points.size() > 3, "Schleifenpunkte fehlen.")
	# der letzte Punkt liegt auf dem Schleifenkreis um b + tangent * LOOP_RADIUS
	var last := path.points[path.points.size() - 1]
	var b := end_gate.point
	var loop_dist := Vector2(last.x, last.z).distance_to(b)
	assert_true(loop_dist <= GatePlanner.LOOP_RADIUS * 2.0 + EPS, "Schleife nicht am Ende.")


## Synthetisch: Ende nahe dem Raster snapped, letzte 30 m gerade.
func test_snap_rebuilds_end() -> void:
	var data := WorldMapData.new()
	var path := RoadPath.new()
	path.kind = RoadPath.Kind.COUNTRY
	path.points = PackedVector3Array(
		[Vector3(600.0, 300.0, 0.0), Vector3(520.0, 300.0, 0.0), Vector3(480.0, 300.0, 0.0)]
	)
	var gates := GatePlanner.apply([path], data)
	var end_gate: GatePlanner.Gate = gates[1]
	assert_true(end_gate.snapped, "Ende bei 600 m nicht gesnapped (148 m zur Kante).")
	assert_almost_eq(end_gate.point.x, 452.0, EPS, "Tor auf Ostkante.")
	var last := path.points[path.points.size() - 1]
	assert_almost_eq(last.x, 452.0, EPS, "letzter Punkt auf der Kante.")
	assert_almost_eq(last.z, end_gate.point.y, EPS, "letzter Punkt am Tor.")
