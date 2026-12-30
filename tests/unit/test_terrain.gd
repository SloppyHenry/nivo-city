extends "res://tests/test_case.gd"
## Tests rund um terrain (zusammengelegt aus 2 Dateien).

# --- terrain_bar ---------------------------------------------------
# Terrain bar without hover (Steam Deck): the brush name is visible, the focused brush shows
# its name and description, − / + change size and strength once per press, every control
# is a gamepad button.


func _bar() -> TerrainBar:
	var bar := TerrainBar.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bar)
	if not bar.is_node_ready():  # the unit run may have no running tree (test_build_houses)
		bar._ready()
		bar._mode._ready()
	bar.visible = true
	return bar


func _mode_button(bar: TerrainBar, i: int) -> Button:
	return bar.find_child("Modus%d" % i, true, false) as Button


func test_name_of_chosen_and_focused_brush() -> void:
	var bar := _bar()
	bar.select_mode(TerrainBrush.Mode.PLATEAU)
	bar._mode._build()  # normally deferred
	assert_eq(bar.shown_name(), "Plateau")
	var hang := _mode_button(bar, TerrainBrush.Mode.HANG)
	hang.focus_entered.emit()
	assert_eq(bar.shown_name(), "Hang", "focused brush is named")
	assert_true(bar._status.text.begins_with("Hang:"), "description in the status")
	hang.focus_exited.emit()
	assert_eq(bar.shown_name(), "Plateau", "back to the chosen brush")
	bar.set_status("bereit")
	assert_eq(bar._status.text, "bereit")
	bar.free()


## The "+" right of the slider of [param key].
func _plus(bar: TerrainBar, key: String) -> Button:
	var row := (bar._sliders[key] as HSlider).get_parent()
	return row.get_child(row.get_child_count() - 1) as Button


func test_steppers_change_size_and_strength() -> void:
	var bar := _bar()
	var got: Array = []
	bar.brush_changed.connect(
		func(_m: int, r: float, s: float, _soil: int) -> void: got.append(Vector2(r, s))
	)
	var plus: Array = [_plus(bar, "radius"), _plus(bar, "staerke")]
	(plus[0] as Button).pressed.emit()
	assert_eq(got.size(), 1, "one step per press")
	(plus[1] as Button).pressed.emit()
	assert_eq(got.size(), 2)
	assert_almost_eq((got[1] as Vector2).x, 44.0, 0.01, "size + 4")
	assert_almost_eq((got[1] as Vector2).y, 1.1, 0.01, "strength + 0.1")
	assert_almost_eq(float((bar._sliders["radius"] as HSlider).value), 44.0, 0.01, "slider follows")
	bar.free()


func test_every_control_is_a_pad_button() -> void:
	var bar := _bar()
	for i: int in TerrainBrush.NAMES.size():
		assert_true(_mode_button(bar, i) != null, "brush %d is a button" % i)
	var gen := bar.find_child("Generator", true, false) as Button
	assert_true(gen != null and gen.tooltip_text != "", "generator toggle has a name")
	var minus := bar.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.text == "−"
	)
	assert_eq(minus.size(), 2, "size and strength have − for the gamepad")
	bar.free()


# --- terrain_follow ------------------------------------------------
# Streets and houses follow the terrain, slope warning, tile mesh, queue.


func _hill() -> HeightField:
	var f := HeightField.create(Rect2(-200, -200, 400, 400))
	var b := TerrainBrush.new()
	b.field = f
	b.radius = 60.0
	for i: int in 40:
		b.stamp(Vector2(60, 0))
	return f


func _poly(a: Vector3, b: Vector3) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = 4
	p.name = "T"
	p.points = [a, b]
	return p


func test_flat_terrain_changes_nothing() -> void:
	var plan := StreetPlanData.new()
	plan.roads = [_poly(Vector3(-100, 0, 0), Vector3(100, 0, 0))]
	var follow := TerrainFollow.new()
	follow.set_field(HeightField.create(Rect2(-200, -200, 400, 400)))
	assert_false(follow.active, "flach = nicht aktiv")
	follow.apply(plan)
	assert_eq(plan.roads[0].points.size(), 2, "keine Punkte dazu")
	assert_eq(plan.roads[0].points[0].y, 0.0, "Höhe unverändert")


func test_roads_follow_hill_and_keep_ends() -> void:
	var f := _hill()
	var plan := StreetPlanData.new()
	plan.roads = [_poly(Vector3(-100, 0, 0), Vector3(150, 0, 0))]
	var follow := TerrainFollow.new()
	follow.set_field(f)
	assert_true(follow.active, "aktiv")
	follow.apply(plan)
	var pts: Array[Vector3] = plan.roads[0].points
	assert_true(pts.size() > 2, "unterteilt")
	assert_almost_eq(pts[0].y, maxf(f.height_at(-100, 0), 0.0), 0.001, "Anfang fest")
	var top := 0.0
	for p: Vector3 in pts:
		top = maxf(top, p.y)
		assert_true(p.y >= 0.0, "nie unter 0")
	assert_true(top > 2.0, "Straße steigt über den Hügel: %.1f" % top)


func test_steep_road_warns() -> void:
	var plan := StreetPlanData.new()
	plan.roads = [_poly(Vector3(0, 0, 0), Vector3(10, 8, 0))]
	assert_eq(TerrainFollow.warnings(plan).size(), 1, "80 % Steigung = Warnung")
	plan.roads = [_poly(Vector3(0, 0, 0), Vector3(100, 2, 0))]
	assert_eq(TerrainFollow.warnings(plan).size(), 0, "2 % ohne Warnung")


func test_house_sits_on_lowest_footprint_point() -> void:
	var f := _hill()
	var foot := PackedVector2Array([Vector2(20, -10), Vector2(60, -10), Vector2(60, 10)])
	var y := TerrainFollow.house_height(f, Vector2(40, 0), foot)
	assert_true(y <= f.height_at(60, 0) + 0.001 and y >= 0.0, "tiefster Punkt")


func test_tile_mesh_partial_equals_full() -> void:
	var f := _hill()
	var t := Vector2i(0, 0)
	assert_false(TerrainTileMesher.is_flat(f, t), "Hügelkachel nicht flach")
	var a := TerrainTileMesher.build(f, t, 1, f)
	f.heights[10] += 0.0
	var b := TerrainTileMesher.build(f, t, 1, f)
	assert_eq(a[0], b[0], "gleiche Eckpunkte bei jedem Neubau")
	var fine := TerrainTileMesher.build(f, t, 2, f)
	var v: PackedVector3Array = a[0]
	var fv: PackedVector3Array = fine[0]
	var n := HeightField.TILE
	for k: int in [0, 5, n]:
		var i := k * (n + 1) + 3
		var j := (k * 2) * (2 * n + 1) + 6
		assert_almost_eq(v[i].y, fv[j].y, 0.01, "Zellmitten decken sich")


func test_water_level_and_untouched_flat() -> void:
	var f := HeightField.create(Rect2(-200, -200, 400, 400))
	assert_true(TerrainTileMesher.is_flat(f, Vector2i(0, 0)), "unberührt")
	f.heights[0] = -3.0
	var arr := TerrainTileMesher.build(f, Vector2i(0, 0), 1, f)
	var v: PackedVector3Array = arr[0]
	assert_true(absf(v[0].y - (-3.0 - TerrainMesh.SINK)) < 0.001, "Meeresgrund")
	var open: PackedByteArray = TerrainTileMesher.build(f, Vector2i(0, 0), 2, f)[4]
	assert_true(not open.is_empty() and open[0] == 1, "Umgebung darüber offen")


func test_queue_runs_in_order_and_reports_progress() -> void:
	var q := TerrainQueue.new()
	var order: Array[int] = []
	for i: int in 3:
		q.add(func() -> void: order.append(i))
	assert_false(q.is_empty(), "gefüllt")
	while not q.is_empty():
		q.run()
	assert_eq(order, [0, 1, 2] as Array[int], "Reihenfolge")
	assert_eq(q.progress(), 1.0, "fertig")


func test_changed_cells_only_where_height_changed() -> void:
	var old := StreetPlanData.new()
	old.roads = [
		_poly(Vector3(0, 0, 0), Vector3(10, 0, 0)), _poly(Vector3(900, 0, 0), Vector3(910, 0, 0))
	]
	var now := StreetPlanData.new()
	now.roads = [
		_poly(Vector3(0, 3, 0), Vector3(10, 3, 0)), _poly(Vector3(900, 0, 0), Vector3(910, 0, 0))
	]
	var cells := TerrainQueue.changed_cells(old, now)
	assert_true(cells.has(Vector2i(0, 0)), "geänderte Straße")
	assert_false(cells.has(Vector2i(28, 0)), "unveränderte Straße nicht")
	assert_true(TerrainQueue.changed_cells(old, old).is_empty(), "nichts geändert")


func test_neontal_base_stays_flat_version_one() -> void:
	var m := MapStore.load_map("res://tools/dev/data/neontal_v1")
	assert_true(m != null, "Neontal-Basis lädt")
	assert_true(m.terrain.is_empty(), "ohne Gelände")
	assert_eq(m.version, 1, "Version 1")
	assert_false(MapCodec.to_dict(m).has("gelaende"), "schreibt kein gelaende")
