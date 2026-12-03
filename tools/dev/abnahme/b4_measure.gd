extends SceneTree
## B4-Messung: Haus setzen/entfernen/tauschen, Block füllen, Grün malen, Gleichheit Teil- gegen
## Gesamtbau, Rückgängig. Start: godot --headless --path . --script tools/dev/abnahme/b4_measure.gd
## Untypisiert (--script). Ausgabe "B4 ..." je Messwert.

var _bm: Node
var _h: Object
var _map: Object
var _times := {}


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	_bm = current_scene.get_node("BuildMode")
	_h = _bm.get("houses")
	_map = _bm.get("map")
	while (
		not _bm.get("roads").store.is_ready()
		or not _h.blocks.poll(true) and _h.blocks.blocks.is_empty()
	):
		await process_frame
	print(
		(
			"B4 Blöcke: %d, Häuser: %d"
			% [_h.blocks.blocks.size(), _h.cells.houses_near(Vector2(0, 0), 5000.0).size()]
		)
	)
	var tw := Time.get_ticks_msec()
	_h.warm("")
	while not _h._warm.is_empty():
		await process_frame
	print("B4 vorladen %d ms" % (Time.get_ticks_msec() - tw))
	_houses()
	await _blocks()
	_green()
	_undo()
	if OS.get_environment("B4_EQUAL") != "":
		_equal()
	for k: String in _times:
		var v: Array = _times[k]
		v.sort()
		print(
			(
				"B4 %s: n=%d median %.1f ms max %.1f ms"
				% [k, v.size(), v[v.size() / 2], v[v.size() - 1]]
			)
		)
	quit()


func _rec(label: String, ms: float) -> void:
	if not _times.has(label):
		_times[label] = []
	_times[label].append(ms)


func _core_houses(n: int) -> Array:
	var out: Array = []
	for p: Object in _h.cells.houses_near(Vector2(0, 0), 380.0):
		out.append(p)
	out.shuffle()
	return out.slice(0, n)


func _houses() -> void:
	var list := _core_houses(10)
	var keys: Array = []
	for p: Object in list:
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		keys.append([p.group + "/" + p.model, o, rad_to_deg(p.transform.basis.get_euler().y)])
		_h.actions.remove(p)
		_rec("haus entfernen", _h.actions.last_ms)
	for k: Array in keys:
		var ok: bool = _h.actions.place(k[0], k[1], 0.0, false)
		if not ok:
			print("B4 setzen abgelehnt: ", k[0], k[1])
		else:
			_rec("haus setzen", _h.actions.last_ms)
	var swap_ok := 0
	for p: Object in _core_houses(10):
		if _h.actions.swap(p, p.group + "/" + p.model):
			swap_ok += 1
			_rec("haus tauschen", _h.actions.last_ms)
	print("B4 tauschen ok=%d" % swap_ok)


func _blocks() -> void:
	var n := 0
	for b: Object in _h.blocks.blocks:
		if b.outer or not b.island.is_empty() or b.polygon.size() < 3:
			continue
		var c: Vector2 = b.polygon[0]
		if absf(c.x) > 300.0 or absf(c.y) > 300.0 or b.area < 1500.0:
			continue
		var q: String = HouseBlocks.quarter_of(b, _map.districts)
		var keys: Array[String] = HouseCatalog.keys_of(q)
		_h.actions.fill_block_async(b, keys, 100 + n)
		_rec("block füllen sichtbar (alte weg)", _h.actions.last_ms)
		while _h.actions.is_busy():
			await process_frame
		_rec("block füllen endgültig", _h.actions.final_ms)
		n += 1
		if n >= 8:
			break
	print("B4 Blöcke gefüllt: %d, Viertel-Einträge %d" % [n, _map.districts.size()])


func _green() -> void:
	var g: Object = _h.green
	g.mode = 1
	g.set_preset("park")
	g.density = 2.0
	g.variety = 60.0
	g.radius = 14.0
	var c := Vector2(60, 60)
	_h.actions.begin_group()
	for i: int in 20:
		g._pos = c + Vector2(i * 6.0, 0.0)
		g.stamp()
		_rec("grün stempel", g.last_ms)
	_h.actions.end_group("Grün malen")
	print("B4 grün objekte: %d" % _map.greenery_objects.size())
	g.mode = 0
	g._pos = Vector2(-40, 90)
	for i: int in 10:
		g._pos += Vector2(7, 0)
		var t0 := Time.get_ticks_usec()
		g.press()
		_rec("pflanze einzeln", float(Time.get_ticks_usec() - t0) / 1000.0)


func _undo() -> void:
	var before: int = _map.buildings_placed.size()
	var g0: int = _map.greenery_objects.size()
	for i: int in 5:
		_bm.call("undo")
	var mid: int = _map.buildings_placed.size()
	for i: int in 5:
		_bm.call("redo")
	print(
		(
			"B4 undo: Häuser %d -> %d -> %d, grün %d -> %d"
			% [before, mid, _map.buildings_placed.size(), g0, _map.greenery_objects.size()]
		)
	)


func _equal() -> void:
	var city: Object = current_scene.get_node("SubViewport/Scene3D/Buildings") if false else null
	var buildings: Object = _bm.get("_scene3d").get_node("Buildings")
	var t0 := Time.get_ticks_msec()
	var full: Array = CityBuildings.plan_all(CityBuildings.PLAN, true)
	print("B4 Gesamtbau %d ms" % (Time.get_ticks_msec() - t0))
	var a := _origins(buildings.placements)
	var b := _origins(full)
	var miss := 0
	for k: String in a:
		if not b.has(k):
			miss += 1
	var extra := 0
	for k: String in b:
		if not a.has(k):
			extra += 1
	print(
		(
			"B4 Gleichheit: teil=%d gesamt=%d nur_teil=%d nur_gesamt=%d"
			% [buildings.placements.size(), full.size(), miss, extra]
		)
	)


func _origins(list: Array) -> Dictionary:
	var out := {}
	for p: Object in list:
		out["%s/%s|%.1f|%.1f" % [p.group, p.model, p.transform.origin.x, p.transform.origin.z]] = true
	return out
