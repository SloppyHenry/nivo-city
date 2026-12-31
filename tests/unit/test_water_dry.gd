extends "res://tests/test_case.gd"
## Dry land: houses, plants and furniture stay out of rivers and lakes, players spawn on a
## street at ground level. Maps without rivers and lakes stay untouched.


## 128 x 128 m at 10 m height, a river along z = 0 (10 m wide) and a lake cell row at z ≈ 44.
static func _field() -> HeightField:
	var f := HeightField.create(Rect2(-64, -64, 128, 128), 8.0)
	f.heights.fill(10.0)
	f.waters.add_river(PackedFloat32Array([-60, 0, 10, 2, 9, 60, 0, 10, 2, 8.5]))
	var cells := PackedInt32Array()
	for ix: int in range(2, 6):
		cells.append(13 * f.cols + ix)  # x -48 … -16, z 40 … 48
	f.waters.add_lake(f, f.center_of(2, 13), 9.5, cells)
	return f


static func _at(x: float, z: float, foot: float) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.model = "test"
	p.transform = Transform3D(Basis.IDENTITY, Vector3(x, 0, z))
	if foot > 0.0:
		p.footprint = PackedVector2Array(
			[
				Vector2(x - foot, z - foot),
				Vector2(x + foot, z - foot),
				Vector2(x + foot, z + foot),
				Vector2(x - foot, z + foot)
			]
		)
	return p


func test_maps_without_rivers_and_lakes_stay_untouched() -> void:
	MapSource.reset()
	var neontal := WaterDry.field_of(MapSource.LEGACY_PLAN)
	assert_true(neontal.waters.is_empty(), "Neontal: only the harbour basins")
	assert_false(neontal.waters.harbours.is_empty(), "Neontal: only the harbour basins")
	assert_true(
		WaterDry.field_of("res://resources/karten/kronhoehe/street_plan.json") == null, "Kronhöhe"
	)
	var list: Array[GlbPlacement] = [_at(0, 0, 4)]
	assert_true(is_same(WaterDry.drop_wet(list, null), list), "dieselbe Liste, nichts geändert")


func test_houses_and_plants_leave_rivers_and_lakes() -> void:
	var list: Array[GlbPlacement] = [
		_at(0, 3, 4), _at(0, 30, 4), _at(-30, 44, 0), _at(30, 44, 0), _at(-30, 44, 6)
	]
	var kept := WaterDry.drop_wet(list, _field())
	assert_eq(kept.size(), 2)
	assert_eq(kept[0].transform.origin, Vector3(0, 0, 30), "Haus neben dem Fluss bleibt")
	assert_eq(kept[1].transform.origin, Vector3(30, 0, 44), "Baum neben dem See bleibt")


func test_nothing_stands_in_a_harbour_basin() -> void:
	var f := _field()
	var box := PackedVector2Array([Vector2(0, 4), Vector2(40, 4), Vector2(40, 40), Vector2(0, 40)])
	f.waters.add_work(WorksBuild.basin(f, box, 1.0, 3.0))
	var list: Array[GlbPlacement] = [_at(20, 20, 0), _at(42, 20, 4), _at(-4, 20, 0), _at(50, 20, 4)]
	var kept := WaterDry.drop_wet(list, f)
	assert_eq(kept.size(), 2, "Baum und Haus im Becken weg")
	assert_eq(kept[0].transform.origin.x, -4.0, "Baum am Kai bleibt")
	assert_eq(kept[1].transform.origin.x, 50.0, "Haus am Kai bleibt")
	var rail := _at(39.75, 20, 0)
	rail.group = "props"
	for look: String in ["", "_neon"]:
		rail.model = "kanalgelaender" + look
		assert_eq(WaterDry.drop_wet([rail], f).size(), 1, "the railing stands at the edge")


## Small map: a street on the ground across the river (z = 0), a tunnel (z = 30) and a bridge
## (z = -30) by their stored heights, a street on the ground at z = 50.
static func _map() -> MapData:
	var m := MapData.new()
	m.terrain = TerrainCodec.encode(_field())
	var rows: Array = [[0.0, NAN], [30.0, 2.0], [-30.0, 20.0], [50.0, 10.0]]
	for i: int in rows.size():
		var z: float = rows[i][0]
		m.nodes.append({"id": 2 * i, "x": -40.0, "z": z, "y": 0.0})
		m.nodes.append({"id": 2 * i + 1, "x": 40.0, "z": z, "y": 0.0})
		var seg := {"id": i, "a": 2 * i, "b": 2 * i + 1, "kind": "strasse", "points": []}
		if not is_nan(float(rows[i][1])):
			seg["profil"] = [[0.0, rows[i][1]], [80.0, rows[i][1]]]
		m.segments.append(seg)
	return m


func test_spawn_avoids_water_tunnel_and_bridge() -> void:
	var m := _map()
	# The street at z = 0 runs inside the river, z = 30 is a tunnel, z = -30 a bridge: every
	# start ends on the dry street at z = 50, away from the lake (x -48 … -16).
	for start: Vector2 in [Vector2(0, 2), Vector2(0, 29), Vector2(10, -29)]:
		m.player_start = {"x": start.x, "z": start.y, "rot": 0.0, "gesetzt": true}
		var at := ServerSpawn.of(m)
		assert_eq(float(at["z"]), 50.0, "trocken am Boden: %s" % at)
		assert_true(float(at["x"]) > -13.0, "nicht am See: %s" % at)


## Benches, lanterns and trees on both banks of the canal: the filter leaves all of them.
func test_neontal_canal_keeps_its_furniture() -> void:
	MapSource.reset()
	var f := WaterDry.field_of(MapSource.LEGACY_PLAN)
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var banks: Array[GlbPlacement] = []
	for o: Dictionary in m.greenery_objects:
		var at := Vector2(float(o["x"]), float(o["z"]))
		var key := str(o["key"])
		if absf(at.x) < 452.0 and at.y > -459.0 and at.y < -435.0:
			var p := _at(at.x, at.y, 0.0)
			p.group = key.get_slice("/", 0)
			p.model = key.get_slice("/", 1)
			banks.append(p)
	assert_true(banks.size() > 200, "railing and furniture: %d" % banks.size())
	assert_eq(WaterDry.drop_wet(banks, f).size(), banks.size(), "nothing stands too near")


func test_neontal_spawn_is_unchanged() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var at := BuildPlayer.start_point(m, Vector2(m.bounds.get_center()))
	var old := MapGeometry.nearest_street(m, at)
	var now := ServerSpawn.of(m)
	assert_eq(Vector2(float(now["x"]), float(now["z"])), old["pos"])
