extends "res://tests/test_case.gd"
## Map check with real tunnels (`bauart: "tunnel"`, stored profile under the ground) and with
## the feature list `braucht` of the map format.

const TUNNEL_IDS: Array[String] = ["tunnel_ohne_ausgang", "portal_unter_wasser"]


## Ring of four flat streets around (0..100, 0..100) on flat ground at height 0.
func _ring() -> MapData:
	var m := MapData.new()
	m.map_name = "Tunnelring"
	m.size = Vector2(400.0, 400.0)
	m.bounds = Rect2(-100.0, -100.0, 300.0, 300.0)
	var corners := [Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	for i: int in 4:
		m.nodes.append({"id": i, "x": corners[i].x, "z": corners[i].y, "y": 0.0})
	for i: int in 4:
		var mid: Vector2 = (corners[i] + corners[(i + 1) % 4]) * 0.5
		m.segments.append(_seg(i + 1, i, (i + 1) % 4, [[mid.x, mid.y, 0.0]]))
	m.player_start = {"x": 50.0, "z": 0.0, "rot": 0.0, "gesetzt": true}
	return m


func _seg(id: int, a: int, b: int, points: Array) -> Dictionary:
	return {
		"id": id, "a": a, "b": b, "class": "GRID", "kind": "strasse", "name": "S", "points": points
	}


## Tunnel from node [param a] to node [param b] (both at height 0) diving to [param depth]
## in the middle; heights as stored profile.
func _tunnel(m: MapData, a: int, b: int, depth: float) -> void:
	var pa := _pos(m, a)
	var pb := _pos(m, b)
	var mid := (pa + pb) * 0.5
	var half := pa.distance_to(pb) * 0.5
	var s := _seg(m.segments.size() + 1, a, b, [[mid.x, mid.y, depth]])
	s["bauart"] = "tunnel"
	s["profil"] = [[0.0, 0.0], [half, depth], [half * 2.0, 0.0]]
	m.segments.append(s)


func _pos(m: MapData, id: int) -> Vector2:
	for n: Dictionary in m.nodes:
		if int(n["id"]) == id:
			return Vector2(float(n["x"]), float(n["z"]))
	return Vector2.ZERO


func _field() -> HeightField:
	return HeightField.create(Rect2(-100.0, -100.0, 400.0, 300.0), 10.0)


func _ids(m: MapData, f: HeightField) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in MapCheck.run(m, -1, f):
		out.append(str(e["id"]))
	return out


func _tunnels() -> bool:
	var ok := MapCheck.native() and ClassDB.class_exists(MapCheckPack.TUNNEL_CLASS)
	assert_true(ok, "Rust-Bibliothek mit Tunneln fehlt")
	return ok


func test_valid_tunnel_has_no_finding() -> void:
	if not _tunnels():
		return
	var m := _ring()
	_tunnel(m, 0, 2, -12.0)
	var ids := _ids(m, _field())
	for id: String in TUNNEL_IDS:
		assert_false(ids.has(id), "%s in %s" % [id, ids])


func test_tunnel_without_exit() -> void:
	if not _tunnels():
		return
	var m := _ring()
	m.nodes.append({"id": 50, "x": 160.0, "z": 50.0, "y": -12.0})
	var s := _seg(9, 1, 50, [[130.0, 25.0, -6.0]])
	s["bauart"] = "tunnel"
	var len := Vector2(100, 0).distance_to(Vector2(160, 50))
	s["profil"] = [[0.0, 0.0], [len, -12.0]]
	m.segments.append(s)
	assert_true(_ids(m, _field()).has("tunnel_ohne_ausgang"))


func test_portal_under_water() -> void:
	if not _tunnels():
		return
	var m := _ring()
	_tunnel(m, 0, 2, -12.0)
	var f := _field()
	var c := f.cell_of(0.0, 0.0)
	f.waters.add_lake(f, Vector2(5.0, 5.0), 2.0, PackedInt32Array([f.idx(c.x, c.y)]))
	var ids := _ids(m, f)
	assert_true(ids.has("portal_unter_wasser"), str(ids))
	assert_false(ids.has("tunnel_ohne_ausgang"))


## Streets without a stored profile follow the ground and are never tunnels.
func test_street_without_profile_is_no_tunnel() -> void:
	var m := _ring()
	m.segments.append(_seg(9, 0, 2, [[50.0, 50.0, -12.0]]))
	var ids := _ids(m, _field())
	for id: String in TUNNEL_IDS:
		assert_false(ids.has(id))


func test_known_feature_profile_gives_no_finding() -> void:
	var m := _ring()
	_tunnel(m, 0, 2, -12.0)
	var d := MapCodec.to_dict(m)
	assert_true((d["braucht"] as Array).has("profil"), str(d.get("braucht")))
	var back := MapCodec.from_dict(d)
	assert_true(back.needs.has("profil"))
	assert_false(_ids(back, _field()).has("merkmal_unbekannt"))


func test_unknown_feature_is_a_finding_and_stays() -> void:
	var m := _ring()
	m.needs = ["profil", "fliegende_autos"]
	var list := MapCheck.run(m)
	var found: Array[Dictionary] = []
	for e: Dictionary in list:
		if str(e["id"]) == "merkmal_unbekannt":
			found.append(e)
	assert_eq(found.size(), 1)
	assert_true(str(found[0]["text"]).contains("fliegende_autos"))
	assert_eq(found[0]["severity"], &"fehler")
	assert_eq(m.needs, ["profil", "fliegende_autos"] as Array[String], "Prüfung ändert nichts")
