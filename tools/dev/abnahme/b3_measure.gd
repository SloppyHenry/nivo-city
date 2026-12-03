extends SceneTree
## B3-Messung: Zeit von der Änderung bis zum fertigen Straßen-Mesh (Kachel-Neubau).
## Start: godot --headless --path . --script tools/dev/abnahme/b3_measure.gd
## Aktionen: gerade Straße mit 2 neuen Kreuzungen, Kurve, Abriss, Typwechsel (je 6, Kern).

const ACTIONS := 6

var _editor: RoadEditor
var _map: MapData
var _rng := RandomNumberGenerator.new()
var _times := {}


func _initialize() -> void:
	_rng.seed = 7
	var streets := StreetBuilder.new()
	root.add_child(streets)
	streets.build()
	_map = MapSource.map_for(MapSource.LEGACY_PLAN)
	var store := RoadStore.new()
	root.add_child(store)
	store.adopt(streets)
	var t0 := Time.get_ticks_msec()
	while not store.is_ready():
		await process_frame
		store.poll()
	print("B3 adopt: %d ms, zellen %d" % [Time.get_ticks_msec() - t0, store.cells.size()])
	_editor = RoadEditor.new()
	var prov := RoadProvisional.new()
	root.add_child(prov)
	_editor.setup(_map, BuildHistory.new(), store, prov)
	for i: int in ACTIONS:
		_straight()
	for i: int in ACTIONS:
		_curve()
	for i: int in ACTIONS:
		_remove()
	for i: int in ACTIONS:
		_retype()
	for k: String in _times:
		var v: Array = _times[k]
		v.sort()
		print(
			(
				"B3 %s: n=%d median %.1f ms max %.1f ms"
				% [k, v.size(), v[v.size() / 2], v[v.size() - 1]]
			)
		)
	quit()


func _record(label: String, ms: float) -> void:
	if not _times.has(label):
		_times[label] = []
	_times[label].append(ms)


func _core_segment() -> Dictionary:
	for k: int in 200:
		var s: Dictionary = _map.segments[_rng.randi() % _map.segments.size()]
		if str(s["kind"]) != "strasse" or str(s["class"]) == "LANE":
			continue
		var idx := MapGeometry.node_index(_map)
		var line := MapGeometry.polyline(s, idx)
		var mid := line[line.size() / 2]
		if absf(mid.x) < 380.0 and absf(mid.y) < 380.0 and line.size() >= 2:
			return s
	return {}


func _straight() -> void:
	var s := _core_segment()
	var line := MapGeometry.polyline(s, MapGeometry.node_index(_map))
	var a := line[0].lerp(line[line.size() - 1], 0.5)
	var d := (line[line.size() - 1] - line[0]).normalized().orthogonal()
	var pts := PackedVector2Array([a, a + d * 110.0])
	var t0 := Time.get_ticks_usec()
	var res := _editor.apply(
		"Gerade", func() -> Dictionary: return RoadEdit.add_polyline(_map, pts, "GRID")
	)
	_finish("gerade", t0)


func _curve() -> void:
	var s := _core_segment()
	var line := MapGeometry.polyline(s, MapGeometry.node_index(_map))
	var a := line[0].lerp(line[line.size() - 1], 0.4)
	var d := (line[line.size() - 1] - line[0]).normalized().orthogonal()
	var pts := PackedVector2Array()
	for k: int in 9:
		var t := float(k) / 8.0
		pts.append(
			(
				a
				+ d * (t * 100.0)
				+ (line[line.size() - 1] - line[0]).normalized() * (sin(t * PI) * 30.0)
			)
		)
	var t0 := Time.get_ticks_usec()
	_editor.apply(
		"Kurve", func() -> Dictionary: return RoadEdit.add_polyline(_map, pts, "COLLECTOR")
	)
	_finish("kurve", t0)


func _remove() -> void:
	var s := _core_segment()
	var t0 := Time.get_ticks_usec()
	_editor.apply(
		"Abriss", func() -> Dictionary: return RoadEdit.remove_segment(_map, int(s["id"]))
	)
	_finish("abriss", t0)


func _retype() -> void:
	var s := _core_segment()
	var cls := "COLLECTOR" if str(s["class"]) != "COLLECTOR" else "GRID"
	var t0 := Time.get_ticks_usec()
	_editor.apply("Typ", func() -> Dictionary: return RoadEdit.set_class(_map, int(s["id"]), cls))
	_finish("typwechsel", t0)


## Sichtbar nach [t0] (Stufe 1) und endgültig (Stufe 2) getrennt festhalten.
func _finish(label: String, t0: int) -> void:
	var visible := float(Time.get_ticks_usec() - t0) / 1000.0
	_record(label, visible)
	_editor.process(true)
	_record(label + " endgueltig", float(Time.get_ticks_usec() - t0) / 1000.0)
