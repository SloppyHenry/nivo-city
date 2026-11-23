extends SceneTree
## B5-Gleichheit: Straßen-Teilneubau nach Gelände (ganze Karte in Fenstern, dann drei Pinselstriche)
## gegen den Gesamtbau derselben Daten (Flächen- und Dreiecksumme je Kachel und Beschriftung).
## Start: godot --headless --path . --script tools/dev/b5_equal.gd

var _edits := int(OS.get_environment("B5__edits")) if OS.get_environment("B5__edits") != "" else 3

var _map: MapData
var _editor: RoadEditor
var _field: HeightField
var _follow := TerrainFollow.new()


func _initialize() -> void:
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
	_field = HeightField.create(_map.bounds.grow(400.0))
	var gen := TerrainGenerator.new()
	gen.seed_value = 3
	if OS.get_environment("B5_FLATGEN") != "":
		gen.hills = 0.0
		gen.mountains = 0.0
		gen.valleys = 0.0
	gen.start(_field)
	gen.finish()
	_follow.set_field(_field)
	_editor.follow = _follow
	_editor.ground = _field
	var all := TerrainQueue.affected(_field.area(), _editor.plan)
	_editor.terrain_changed({}, all)
	_editor.process(true)
	var brush := TerrainBrush.new()
	brush.field = _field
	brush.radius = 60.0
	brush.strength = 3.0
	for i: int in _edits:
		var p := Vector2(-150.0 + i * 120.0, 60.0 + i * 50.0)
		for k: int in 6:
			brush.stamp(p)
		var box := Rect2(p - Vector2(70, 70), Vector2(140, 140))
		_editor.terrain_changed({}, TerrainQueue.affected(box, _editor.plan))
		_editor.process(true)
	_compare(store)
	quit()


func _compare(store: RoadStore) -> void:
	var plan := MapPlan.to_plan(_map, _field)
	_follow.apply(plan)
	var full := RoadSurfaces.build_plan(plan, _field)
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
			(
				"EQ5 %d Striche, %d Kacheln, Gesamtflaeche %.0f m2: groesste Abweichung je Kachel+Material "
				+ "%.2f m2 (%.1f %%), Dreiecke Teilneubau %d gegen Gesamtbau %d"
			)
			% [_edits, tiles.size(), total, worst, worst_rel * 100.0, tri_a, tri_b]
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
