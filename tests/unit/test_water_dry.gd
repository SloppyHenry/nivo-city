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
	assert_null(WaterDry.field_of(MapSource.LEGACY_PLAN), "Neontal hat keine Gewässer")
	assert_null(WaterDry.field_of("res://resources/karten/kronhoehe/street_plan.json"), "Kronhöhe")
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
	m.player_start = {"x": 0.0, "z": 2.0, "rot": 0.0, "gesetzt": true}
	var at := ServerSpawn.of(m)
	assert_eq(float(at["z"]), 0.0, "auf der Straße am Fluss")
	assert_true(absf(float(at["x"])) > 8.0, "nicht im Fluss: %s" % at)
	m.player_start = {"x": 0.0, "z": 29.0, "rot": 0.0, "gesetzt": true}
	at = ServerSpawn.of(m)
	assert_eq(float(at["z"]), 50.0, "nicht im Tunnel: %s" % at)
	m.player_start = {"x": 10.0, "z": -29.0, "rot": 0.0, "gesetzt": true}
	at = ServerSpawn.of(m)
	assert_eq(float(at["z"]), 0.0, "nicht auf der Brücke: %s" % at)
	assert_true(absf(float(at["x"])) > 8.0)


func test_neontal_spawn_is_unchanged() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var at := BuildPlayer.start_point(m, Vector2(m.bounds.get_center()))
	var old := MapGeometry.nearest_street(m, at)
	var now := ServerSpawn.of(m)
	assert_eq(Vector2(float(now["x"]), float(now["z"])), old["pos"])
