extends "res://tools/dev/abnahme/werkzeug_eingabe_test.gd"
## Map editor: a rebuilt street, a new street, and a river drawn and undone follow in small steps
## (streets, bridge parts, terrain, houses, lights, sidewalks, lanes, solid things). The result
## must be what building everything at once gives, and the city a fresh load of the map shows.
## Heights are left out of the second comparison and places may differ by [constant NEAR]:
## storing the street profiles in the map rounds them, also without any change.
## Lamps, street furniture and street trees are only planned when a map loads; left out too.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/strasse_schritte_test.gd
## Output as in werkzeug_eingabe_test.gd; further argument: folder of the map. Untyped (--script).

## Coordinates are compared to this many metres.
const GRID := 0.05
## Distance (m) that still counts as the same place after loading.
const NEAR := 0.12

## Place as written in [method _points] -> model (to name what differs).
var _names := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args().slice(1)
	if not args.is_empty():
		MapSource.active_dir = args[0]
	super()


func _run() -> void:
	await _open()
	TestKarte.setup(bm, "strasse_schritte")
	await calm()
	await _reload()  # the first storing rounds the streets of the map, also without a change
	TestKarte.setup(bm, "strasse_schritte")
	await _change()
	var stepped := _state()
	var full := await _at_once()
	for part: String in full:
		_compare(part + " wie in einem Rutsch", stepped[part], full[part])
	await _reload()
	var fresh := _state()
	for part: String in ["Ampeln", "Fußgängerampeln", "Gehwegnetz", "Spuren", "Orte"]:
		var gone := _far(stepped[part], fresh[part])
		var off := gone + _far(fresh[part], stepped[part])
		var names := off.map(func(p: String) -> String: return _names.get(p, p))
		check(
			part + " wie neu geladen",
			off.is_empty(),
			(
				"%d zu viel, %d zu wenig %s"
				% [gone.size(), off.size() - gone.size(), names.slice(0, 8)]
			)
		)
	for part: String in ["Häuser", "Gelände"]:
		_compare(part + " wie neu geladen", stepped[part], fresh[part])
	TestKarte.cleanup()
	print("WERKZEUG ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Saves the map and opens it again.
func _reload() -> void:
	bm.roads.save()
	MapSource.active_dir = TestKarte.dir()
	reload_current_scene()
	await frames(5)
	await _open()
	await calm()


func _open() -> void:
	await frames(200)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	bm = current_scene.get_node("BuildMode")
	map = bm.map
	input = bm.input_handler
	while not bm.roads.store.is_ready():
		await process_frame


## Waits until everything has followed the last change, the life of the city included.
func calm() -> void:
	var quiet := 0
	var n := 0
	var busy := {}
	while quiet < 30 and n < 6000:
		await process_frame
		n += 1
		busy = {
			"Gelände": bm.terrain.is_busy() or bm.terrain.view.is_busy(),
			"Straßen": bm.roads.editor.is_busy(),
			"Häuser": bm.houses.resettle.is_busy(),
			"Leben": bm.roads.life.is_busy(),
			"Ampeln": bm._life._lights_pending != null,
		}
		quiet = 0 if busy.values().has(true) else quiet + 1
	check("Alles ist nachgezogen", quiet >= 30, busy)


func _change() -> void:
	var editor: RoadEditor = bm.roads.editor
	var seg := _long_street()
	var idx := MapGeometry.node_index(map)
	var line := MapGeometry.polyline(seg, idx)
	var other := "MAIN" if str(seg["class"]) != "MAIN" else "COLLECTOR"
	editor.apply("Umbau", RoadEdit.set_class.bind(map, int(seg["id"]), other))
	await frames(20)  # the next change comes while this one is still being built in
	spot = _free_spot()
	var road := PackedVector2Array([spot + Vector2(-60, 0), spot + Vector2(60, 0)])
	editor.apply("Neu", RoadEdit.add_polyline.bind(map, road, "COLLECTOR"))
	await calm()
	var water: Object = input.water
	water.width = 30.0
	water.points = PackedVector2Array(
		[line[0] + Vector2(-150, 40), line[0], line[0] + Vector2(150, 40)]
	)
	water.finish_river()
	await calm()
	bm.undo()
	await calm()


## The longest street of a class cars use much.
func _long_street() -> Dictionary:
	var idx := MapGeometry.node_index(map)
	var best := {}
	var most := 0.0
	for s: Dictionary in map.segments:
		var pts := MapGeometry.polyline(s, idx)
		var l := pts[0].distance_to(pts[-1])
		if str(s["class"]) in ["GRID", "COLLECTOR", "MAIN"] and l > most:
			most = l
			best = s
	return best


## What stands in the city: part -> sorted entries.
func _state() -> Dictionary:
	var life: CityLife = bm._life
	var out := {"Fahrbahnen": bm.roads.store.cells.duplicate()}
	out["Brückenteile"] = bm.terrain.view._kit.parts_shown() if bm.terrain.view._kit != null else []
	out["Ampeln"] = _points(life.traffic_layout.vehicle_positions)
	out["Fußgängerampeln"] = _points(life.traffic_layout.ped_positions)
	out["Gehwegnetz"] = _points(Array(life.walks.graph.nodes))
	out["Spuren"] = _points(life.lanes.pieces.map(func(p: Object) -> Variant: return p.points[0]))
	out["Festes"] = _points(Array(life.solids.points()))
	out["Feste Teile"] = [str(life.solids.count())]
	out["Orte"] = _points(_places(life.citizens))
	var houses: Array = []
	for c: Vector2i in bm.houses.cells.house_cells():
		for p: GlbPlacement in bm.houses.cells.houses_of(c):
			houses.append("%s %s" % [p.model, p.transform.origin.snappedf(GRID)])
	houses.sort()
	out["Häuser"] = houses
	out["Gelände"] = _tiles()
	return out


func _places(people: CitizenSpawner) -> Array:
	var out: Array = []
	for i: int in people.place_models.size() - bm._life.furniture_plan.size():
		if people.place_models[i].begins_with("baeume/"):
			continue
		out.append(Vector2(people.place_data[i * 4], people.place_data[i * 4 + 1]))
		_names[_points([out[-1]])[0]] = people.place_models[i]
	return out


## The same parts built for the map as it is now, without steps and without what was there.
func _at_once() -> Dictionary:
	var editor: RoadEditor = bm.roads.editor
	var plan := RoadPlanJob.make(map, editor.ground, editor.follow)
	var whole := RoadExact.Pass.new()
	whole.plan = plan
	whole.ground = editor.ground
	RoadExact.run(whole)
	var kit := KitModels.new()
	kit.sync(plan.kind_index)
	bm._life.rebuild_traffic(StreetGraph.build(plan), plan)
	bm._life.refresh_places(bm.houses.cells.all_placed())
	bm.terrain.view.refresh_all()
	await calm()
	var out := _state()
	out["Fahrbahnen"] = whole.diff
	out["Brückenteile"] = kit.parts_shown()
	kit.free()
	return out


## The points of [param a] (written as in [method _points]) with none of [param b] near them on
## the map.
func _far(a: Array, b: Array) -> Array:
	var there := {}
	for p: String in b:
		var at := _flat(p)
		there.get_or_add(Vector2i((at / NEAR).floor()), []).append(at)
	return a.filter(
		func(p: String) -> bool:
			var at := _flat(p)
			var c := Vector2i((at / NEAR).floor())
			for k: int in 9:
				for q: Vector2 in there.get(c + Vector2i(k % 3 - 1, k / 3 - 1), []):
					if q.distance_to(at) <= NEAR:
						return false
			return true
	)


func _flat(p: String) -> Vector2:
	var parts := p.trim_prefix("(").trim_suffix(")").split(", ")
	return Vector2(float(parts[0]), float(parts[-1]))


## Middle height and size of every terrain tile.
func _tiles() -> Array:
	var out: Array = []
	var tiles: Dictionary = bm.terrain.view._tiles
	for t: Vector2i in tiles:
		var arrays: Array = tiles[t].mesh.surface_get_arrays(0)
		var sum := 0.0
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			sum += v.y
		var n: int = arrays[Mesh.ARRAY_VERTEX].size()
		out.append("%s %d %.2f" % [t, n, sum / maxi(n, 1)])
	out.sort()
	return out


func _points(list: Array) -> Array:
	var out: Array = list.map(func(p: Variant) -> String: return str(p.snappedf(GRID)))
	out.sort()
	return out


func _compare(part: String, a: Variant, b: Variant) -> void:
	if b is Dictionary:
		var off: Array = []
		for c: Vector2i in b.merged(a):
			if not RoadCellCompare.same(a.get(c, {}), b.get(c, {})):
				off.append(c)
		check(part, off.is_empty(), "%d von %d" % [off.size(), b.size()])
		return
	var left := {}
	for x: Variant in b:
		left[x] = left.get(x, 0) + 1
	var more: Array = []
	for x: Variant in a:
		if left.get(x, 0) > 0:
			left[x] -= 1
		else:
			more.append(x)
	var less := left.keys().filter(func(x: Variant) -> bool: return left[x] > 0)
	var text := "%d Teile, zu viel %s, zu wenig %s" % [b.size(), more.slice(0, 3), less.slice(0, 3)]
	check(part + " (%d/%d)" % [more.size(), less.size()], more == less, text)
