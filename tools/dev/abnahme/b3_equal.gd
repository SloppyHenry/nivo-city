extends SceneTree
## B3-Gleichheit: Kachel-Neubau nach vielen Änderungen gegen den Gesamtbau derselben
## Kartendaten (Flächen- und Dreiecksumme je Kachel und Beschriftung).
## Start: godot --headless --path . --script tools/dev/abnahme/b3_equal.gd

const EDITS := 12

var _map: MapData
var _editor: RoadEditor
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 21
	var streets := StreetBuilder.new()
	root.add_child(streets)
	streets.build()
	_map = MapSource.map_for(MapSource.LEGACY_PLAN)
	var store := RoadStore.new()
	root.add_child(store)
	store.adopt(streets)
	while not store.is_ready():
		await process_frame
		store.poll()
	_editor = RoadEditor.new()
	var prov := RoadProvisional.new()
	root.add_child(prov)
	_editor.setup(_map, BuildHistory.new(), store, prov)
	if EDITS < 0:
		var l := PackedVector2Array([Vector2(0, -250), Vector2(0, -130)])
		_editor.rebuild.run(store, _editor.plan, _editor.ground, RoadRebuild.dirty_cells([l]))
	for i: int in maxi(EDITS, 0):
		_edit(i)
		_editor.process(true)
	_compare(store)
	quit()


func _edit(i: int) -> void:
	var s := _segment()
	var line := MapGeometry.polyline(s, MapGeometry.node_index(_map))
	var a := line[0].lerp(line[line.size() - 1], 0.5)
	var d := (line[line.size() - 1] - line[0]).normalized()
	match i % 4:
		0, 1:
			var pts := PackedVector2Array([a, a + d.orthogonal() * 90.0])
			_editor.apply(
				"Gerade", func() -> Dictionary: return RoadEdit.add_polyline(_map, pts, "GRID")
			)
		2:
			_editor.apply(
				"Abriss", func() -> Dictionary: return RoadEdit.remove_segment(_map, int(s["id"]))
			)
		3:
			var cls := "COLLECTOR" if str(s["class"]) != "COLLECTOR" else "GRID"
			_editor.apply(
				"Typ", func() -> Dictionary: return RoadEdit.set_class(_map, int(s["id"]), cls)
			)


func _segment() -> Dictionary:
	while true:
		var s: Dictionary = _map.segments[_rng.randi() % _map.segments.size()]
		if str(s["kind"]) != "strasse" or str(s["class"]) == "LANE":
			continue
		var line := MapGeometry.polyline(s, MapGeometry.node_index(_map))
		var mid := line[line.size() / 2]
		if absf(mid.x) < 380.0 and absf(mid.y) < 380.0:
			return s
	return {}


func _compare(store: RoadStore) -> void:
	var plan := MapPlan.to_plan(_map, GroundHeight.new())
	var full := RoadSurfaces.build_plan(plan, GroundHeight.new())
	var ref := RoadStore.new()
	for label: String in full:
		var parts := SurfaceCells.split(full[label], RoadStore.CELL)
		for c: Vector2i in parts:
			if not ref.cells.has(c):
				ref.cells[c] = {}
			ref.cells[c][label] = parts[c]
	_cells(store, ref)
	var a := store.tile_areas()
	var b := ref.tile_areas()
	var worst := 0.0
	var worst_rel := 0.0
	var total := 0.0
	var tiles := {}
	for t: Vector2i in a:
		tiles[t] = true
	for t: Vector2i in b:
		tiles[t] = true
	for t: Vector2i in tiles:
		var labels := {}
		for l: String in a.get(t, {}):
			labels[l] = true
		for l: String in b.get(t, {}):
			labels[l] = true
		for l: String in labels:
			var x: float = a.get(t, {}).get(l, 0.0)
			var y: float = b.get(t, {}).get(l, 0.0)
			total += y
			if absf(x - y) > 150.0:
				print("EQ   kachel %s %s: neu %.0f gesamt %.0f" % [t, l, x, y])
			worst = maxf(worst, absf(x - y))
			worst_rel = maxf(worst_rel, absf(x - y) / maxf(y, 50.0))
	var ta := store.tri_counts()
	var tb := ref.tri_counts()
	var tri_a := 0
	var tri_b := 0
	for l: String in ta:
		tri_a += ta[l]
	for l: String in tb:
		tri_b += tb[l]
	print(
		(
			"EQ %d Aenderungen, %d Kacheln, Gesamtflaeche %.0f m2: "
			+ "groesste Abweichung je Kachel+Material %.2f m2 (%.1f %%), "
			+ (
				"Dreiecke Kachel-Neubau %d gegen Gesamtbau %d"
				% [EDITS, tiles.size(), total, worst, worst_rel * 100.0, tri_a, tri_b]
			)
		)
	)


func _cells(store: RoadStore, ref: RoadStore) -> void:
	var n := 0
	for c: Vector2i in ref.cells:
		for l: String in ref.cells[c]:
			var y := RoadSurfaces.area_of(ref.cells[c][l])
			var x := 0.0
			if store.cells.has(c) and store.cells[c].has(l):
				x = RoadSurfaces.area_of(store.cells[c][l])
			if absf(x - y) > 20.0 and n < 14:
				n += 1
				print("EQ   zelle %s %s: neu %.0f gesamt %.0f" % [c, l, x, y])
