extends "res://tests/test_case.gd"
## One height model while building streets: the height of the next point, a clicked point
## keeps its height, back at ground level after a tunnel, the underground view follows the
## preview, and the central demolish tool finds streets.


class Plateau:
	extends GroundHeight

	func height_at(_x: float, _z: float) -> float:
		return 12.0


func _lift() -> RoadLift:
	var lift := RoadLift.new()
	lift.editor = RoadEditor.new()
	lift.editor.plan = StreetPlanData.new()
	return lift


func _line() -> Dictionary:
	return {"line": PackedVector2Array([Vector2(0, 0), Vector2(200, 0)]), "cls": "GRID"}


func test_clicked_point_keeps_its_height() -> void:
	var lift := _lift()
	for i: int in 4:
		lift.step(1)
	assert_almost_eq(lift.offset, 4.0 * RoadLift.STEP, 0.001, "eine Höhe in festen Stufen")
	lift.fix_start()
	for i: int in 4:
		lift.step(-1)
	lift.forced = StreetKind.BRIDGE
	var out := lift.profile(_line())
	var pts: Array[Vector3] = out["abs"]
	assert_almost_eq(pts[0].y, 4.0 * RoadLift.STEP, 0.001, "Start behält die Klick-Höhe")
	assert_almost_eq(pts[pts.size() - 1].y, 0.0, 0.001, "Ende am Boden: Rampe")
	assert_true(out["hand"] and out["store"], "wird gespeichert")
	assert_eq(int(out["forced"]), StreetKind.BRIDGE, "als Brücke")


## Between two raised (or lowered) points the street stays up (or down).
func test_piece_between_two_heights_does_not_sag() -> void:
	if not TerrainFollow.native():
		return
	for dir: int in [1, -1]:
		var lift := _lift()
		for i: int in 5:
			lift.step(dir)
		lift.fix_start()
		var want := dir * 5.0 * RoadLift.STEP
		for p: Vector3 in lift.profile(_line())["abs"] as Array[Vector3]:
			assert_almost_eq(p.y, want, 0.01, "bleibt auf %d m" % roundi(want))


func test_page_keys_only_move_the_one_height() -> void:
	var lift := _lift()
	assert_true(lift.key(KEY_PAGEDOWN), "Bild ab")
	assert_almost_eq(lift.offset, -RoadLift.STEP, 0.001, "tiefer")
	assert_almost_eq(lift.start_offset, 0.0, 0.001, "keine zweite Höhe")
	assert_false(lift.key(KEY_A), "andere Tasten nicht")


## Bug: after building below ground and going back to height 0 the next street stayed
## below the terrain (hidden start height), its preview invisible and too steep.
func test_back_at_ground_after_a_tunnel() -> void:
	var lift := _lift()
	for i: int in 6:
		lift.step(-1)
	lift.fix_start()
	var deep := lift.profile(_line())
	assert_true((deep["abs"] as Array[Vector3])[0].y < -10.0, "Tunnelstart unten")
	assert_true(lift.goes_below({}, false), "Untergrundansicht beim tiefen Punkt")
	for i: int in 6:
		lift.step(1)
	lift.fix_start()
	var flat := lift.profile(_line())
	var pts: Array[Vector3] = flat["abs"]
	assert_almost_eq(pts[0].y, 0.0, 0.001, "neuer Start am Boden")
	assert_almost_eq(pts[pts.size() - 1].y, 0.0, 0.001, "Ende am Boden")
	assert_almost_eq(float(flat["grade"]), 0.0, 0.001, "eben")
	assert_false(bool(flat["hand"]), "nichts gehoben")
	assert_false(lift.goes_below({}, false), "Ansicht wieder normal")


func test_underground_view_follows_the_preview() -> void:
	var lift := _lift()
	var tunnel := {"info": {"len_%d" % StreetKind.TUNNEL: 40.0}}
	assert_true(lift.goes_below(tunnel, true), "Tunnel in der Vorschau")
	assert_false(lift.goes_below(tunnel, false), "ohne Vorschau nicht")
	var ramp := {"info": {"start_height": -4.0, "end_height": 0.0}}
	assert_true(lift.goes_below(ramp, true), "Start unter Gelände")
	assert_false(lift.goes_below({"info": {"end_height": 6.0}}, true), "Brücke: oben")


func _map() -> MapData:
	var m := MapData.new()
	m.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 100.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	return m


func test_central_demolish_finds_the_street() -> void:
	var d := RoadDemolish.new()
	d.editor = RoadEditor.new()
	d.editor.map = _map()
	var on := d.hit(Vector2(50, 2))
	assert_false(on.is_empty(), "auf der Fahrbahn")
	var half := StreetGraph.band_half(RoadRules.class_index("GRID"))
	assert_false(d.hit(Vector2(50, half - 0.2)).is_empty(), "auf dem Gehweg")
	assert_true(d.hit(Vector2(50, half + 3.0)).is_empty(), "daneben nicht")
	d.editor.plan = StreetPlanData.new()
	var high := StreetPlanData.Poly.new()
	high.seg = 0
	high.points = [Vector3(0, 0, 0), Vector3(100, 10, 0)]
	d.editor.plan.roads = [high]
	assert_almost_eq(d.path(on)[1].y, 10.0, 0.001, "rote Vorschau auf Straßenhöhe")


## A street 10 m up or down along z = 0 and the lift to build across it.
func _over(y: float) -> RoadLift:
	var lift := _lift()
	var m := _map()
	m.segments[0]["profil"] = [[0.0, y], [100.0, y]]
	m.segments[0]["profil_hand"] = true
	lift.editor.map = m
	lift.editor.plan = MapPlan.to_plan(m, GroundHeight.new())
	return lift


## Bug: a click at ground level above a tunnel or below a bridge joined that street.
func test_click_above_a_tunnel_stays_on_the_ground() -> void:
	for y: float in [-10.0, 10.0]:
		var lift := _over(y)
		var m := lift.editor.map
		var at := Vector2(50, 0)
		var s := RoadSnap.snap(m, [], at + Vector2(0, 1), null, false, 8.0, lift)
		assert_eq(str(s["kind"]), "free", "rastet nicht auf %d m ein" % roundi(y))
		lift.aim(at)
		lift.fix_start()
		var d := lift.profile({"line": PackedVector2Array([at, Vector2(50, 80)]), "cls": "GRID"})
		for p: Vector3 in d["abs"] as Array[Vector3]:
			assert_almost_eq(p.y, 0.0, 0.01, "bleibt am Boden")
		assert_true(bool(d["store"]) and not bool(d["hand"]), "Höhe gespeichert, nicht gehoben")
		RoadLift.build(m, [d], {"houses": [], "kit": [], "props": [], "green": []}, lift.level)
		assert_eq(m.segments.size(), 2, "die andere Straße bleibt ungeteilt")
		assert_eq(m.nodes.size(), 4, "eigene Knoten")
		if TerrainFollow.native():
			var plan := MapPlan.to_plan(m, GroundHeight.new())
			TerrainFollowNative.apply(plan, null)
			assert_almost_eq(plan.roads[1].points[0].y, 0.0, 0.01, "auch im Straßenplan")
			assert_almost_eq(plan.roads[0].points[0].y, y, 0.01, "andere unverändert")


## Bug: a loose street end next to a tunnel (up to 15 m) was hooked onto it, without surface.
func test_loose_end_near_a_tunnel_or_bridge_keeps_its_street() -> void:
	for y: float in [-10.0, 10.0, 0.0]:
		for start: float in [1.0, 15.0]:
			var plan := StreetPlanData.new()
			for pts: Array[Vector3] in (
				[
					[Vector3(0, y, 0), Vector3(200, y, 0)] as Array[Vector3],
					[Vector3(100, 0, start), Vector3(100, 0, 80)] as Array[Vector3],
				]
				as Array[Array]
			):
				var p := StreetPlanData.Poly.new()
				p.cls = StreetGraph.Class.GRID
				p.points = pts
				plan.roads.append(p)
			var g := StreetGraph.build(plan)
			assert_eq(g.edges.size(), 3 if is_zero_approx(y) else 2, "%d m, Start %d" % [y, start])


func test_joins_at_the_same_height_and_at_open_ends() -> void:
	var lift := _over(-10.0)
	lift.offset = -10.0
	assert_eq(int(lift.level.segment_at(Vector2(50, 1), 4.0, -10.0)["seg"]["id"]), 0, "unten")
	var below := lift.profile(
		{"line": PackedVector2Array([Vector2(50, 80), Vector2(50, 0)]), "cls": "GRID"}
	)
	RoadLift.build(
		lift.editor.map, [below], {"houses": [], "kit": [], "props": [], "green": []}, lift.level
	)
	assert_eq(lift.editor.map.segments.size(), 3, "Einmündung im Tunnel teilt ihn")
	var open := _over(-10.0)
	open.aim(Vector2(100, 0))
	open.fix_start()
	assert_almost_eq(open.start_offset, -10.0, 0.01, "am offenen Ende geht es unten weiter")
	assert_eq(open.level.node_at(Vector2(100, 0), 2.0, 10.0), -1, "10 m höher nicht")


## Bug: outlines of houses and blocks lay at height 0, below raised terrain.
func test_outlines_lie_on_the_terrain() -> void:
	var g := Plateau.new()
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 40), Vector2(0, 40)])
	var ring := HousePreview.ring_mesh(poly, g).get_aabb()
	assert_almost_eq(ring.position.y, 12.0 + HousePreview.RING_Y, 0.01, "Umriss")
	var body := RoadPreview.prisms([poly] as Array[PackedVector2Array], g).get_aabb()
	assert_almost_eq(body.position.y, 12.2, 0.01, "Körper steht auf dem Gelände")
	assert_almost_eq(HousePreview.ring_mesh(poly).get_aabb().position.y, HousePreview.RING_Y, 0.01)


func test_road_bar_has_no_demolish_and_one_height() -> void:
	for m: Array in RoadBar.MODES:
		assert_false(str(m[1]) == "Abriss", "Abriss nur zentral")
	var row := RoadKindRow.new()
	row._ready()
	var texts: Array[String] = []
	for c: Node in row.get_children():
		if c is Button:
			texts.append((c as Button).text)
	assert_false(texts.has("−") or texts.has("+"), "keine zweite Höhenstufe")
	assert_true(texts.has("Auto") and texts.has("Untergrund"), "Bauart und Ansicht")
	row.auto_underground(true)
	assert_true(row.is_underground(), "Ansicht folgt der Vorschau")
	row.auto_underground(false)
	assert_false(row.is_underground(), "und wieder zurück")
	row.free()


func test_far_lines_lie_on_a_raised_street() -> void:
	var m := _map()
	m.segments[0]["profil"] = [[0.0, 0.0], [50.0, 10.0], [100.0, 10.0]]
	m.segments[0]["profil_hand"] = true
	var far := FarStreets.new()
	far.build(m)
	var top := -INF
	for c: Node in far.get_children():
		top = maxf(top, (c as MeshInstance3D).get_aabb().end.y)
	assert_true(top > 10.0 and top < 11.5, "Linien auf der Brücke: %.1f" % top)
	far.free()
