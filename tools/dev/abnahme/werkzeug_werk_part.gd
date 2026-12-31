extends RefCounted
## Part `werk` of werkzeug_eingabe_test.gd: the power station, its canals, the river, the access
## road and the forest of the city map with real input: clicked, changed, undone, saved, loaded.

const REACTOR := Vector2(-450, 1202)
const INLET := Vector2(-800, 1308)
const OUTLET := Vector2(-760, 1347)
const RIVER := Vector2(-919, 1176)
## Outline for the outlet canal dug again by hand, clear of the river.
const DUG: Array[Vector2] = [
	Vector2(-900, 1352), Vector2(-790, 1343), Vector2(-789, 1352), Vector2(-899, 1361)
]


static func run(t: Object) -> void:
	await _look(t)
	await _props(t)
	await _streets(t)
	await _water(t)
	await _trees(t)
	await _reload(t)


static func _line(t: Object, cls: String, near: Vector2) -> Dictionary:
	var idx: Dictionary = MapGeometry.node_index(t.map)
	var best := {}
	var far := INF
	for s: Dictionary in t.map.segments:
		if str(s["class"]) != cls:
			continue
		var line := MapGeometry.polyline(s, idx)
		var at: Vector2 = line[0].lerp(line[1], 0.5)
		if at.distance_to(near) < far:
			far = at.distance_to(near)
			best = {"seg": s, "at": at, "end": line[line.size() - 1]}
	return best


static func _title(t: Object) -> String:
	var p: Object = t.dock.props
	if not p.visible:
		return ""
	var rows := []
	for l: Node in p.find_children("*", "Label", true, false):
		rows.append(l.text)
	return " | ".join(rows)


## Back to "Auswählen"; Esc with nothing left to cancel would leave the editor.
static func _leave(t: Object) -> void:
	for i: int in 4:
		if t.tool() != "select":
			await t.key(KEY_ESCAPE)


static func _pick(t: Object, name: String, at: Vector2, want: String) -> void:
	await t.click(at)
	await t.shot("werk_" + name.to_lower().validate_filename().replace(" ", "_"))
	var said := _title(t)
	t.check("Anklicken: " + name, want in said, said)
	if t.dock.props.visible:
		await t.key(KEY_ESCAPE)


static func _look(t: Object) -> void:
	await _pick(t, "Reaktor", REACTOR, "eaktor")
	await _pick(t, "Zufahrt", _line(t, "COLLECTOR", Vector2(-200, 1266))["at"], "Sammler")
	await _pick(t, "Waldweg", _line(t, "FOREST", Vector2(1200, 1100))["at"], "Waldweg")
	await _pick(t, "Leinpfad", _line(t, "GRAVEL", Vector2(-800, 1325))["at"], "Schotter")
	await _pick(t, "Baum", _tree(t), "Pflanze")
	await _pick(t, "Kanal", INLET, "Hafenbecken")
	await _pick(t, "Fluss", RIVER, "Fluss der Weltkarte")


## The buttons in the properties: remove a tree and a canal, and take the tree's kind.
static func _props(t: Object) -> void:
	var at := _tree(t)
	var n0: int = t.map.greenery_objects.size()
	await t.click(at)
	await t.press(_button(t, "Entfernen"))
	t.check("Baum: Knopf Entfernen", t.map.greenery_objects.size() == n0 - 1)
	await t.undo()
	t.check("Baum: Strg+Z", t.map.greenery_objects.size() == n0)
	await t.click(at)
	await t.press(_button(t, "Bearbeiten"))
	var key: String = t.bm.houses.bar.green_key()
	t.check("Baum: Bearbeiten nimmt die Art", t.tool() == "green" and "baeume/" in key, key)
	await _leave(t)
	var b0 := _basins(t)
	await t.click(INLET)
	await t.press(_button(t, "Entfernen"))
	await t.idle()
	t.check("Kanal: Knopf Entfernen", _basins(t) == b0 - 1, _basins(t))
	await t.undo()
	t.check("Kanal: Strg+Z", _basins(t) == b0, _basins(t))


static func _button(t: Object, text: String) -> Button:
	for b: Node in t.dock.props.find_children("*", "Button", true, false):
		if b.text == text and not b.is_queued_for_deletion():
			return b
	return null


static func _class_of(t: Object, id: int) -> String:
	for s: Dictionary in t.map.segments:
		if int(s["id"]) == id:
			return str(s["class"])
	return "weg"


static func _streets(t: Object) -> void:
	await t.choose("street")
	for e: Array in [
		["Waldweg", "FOREST", Vector2(1200, 1100), "GRAVEL"],
		["Zufahrt", "COLLECTOR", Vector2(-200, 1266), "GRID"],
	]:
		var hit := _line(t, e[1], e[2])
		var id := int(hit["seg"]["id"])
		await t.key(KEY_4, true)
		t.bm.roads.bar.select_class(e[3])
		await t.click(hit["at"])
		await t.idle()
		var now := _class_of(t, id)
		t.check("%s umbauen" % e[0], now == e[3], "%s -> %s" % [e[1], now])
		await t.shot("werk_umbau_" + str(e[0]).to_lower())
		await t.undo()
		t.check("%s: Strg+Z" % e[0], _class_of(t, id) == e[1], _class_of(t, id))
	await t.key(KEY_5, true)
	t.check("Umschalt+5 = Verschieben", t.bm.roads.tool.mode == RoadTool.Mode.MOVE)
	var path := _line(t, "FOREST", Vector2(1200, 1100))
	var from: Vector2 = RoadEdit.node_pos(t.map, int(path["seg"]["a"]))
	await t.click(from)
	await t.click(from + Vector2(7, 5))
	await t.idle()
	var off: float = RoadEdit.node_pos(t.map, int(path["seg"]["a"])).distance_to(from)
	t.check("Waldweg: Knoten verschoben", off > 3.0, off)
	await t.undo()
	off = RoadEdit.node_pos(t.map, int(path["seg"]["a"])).distance_to(from)
	t.check("Waldweg: Strg+Z", off < 0.01, off)
	await _leave(t)


static func _basins(t: Object) -> int:
	return t.bm.terrain.field.waters.harbours.list.size()


static func _water(t: Object) -> void:
	var n0 := _basins(t)
	await t.key(KEY_X)
	await t.key(KEY_1, true)
	for e: Array in [["Einlaufkanal", INLET], ["Auslaufkanal", OUTLET]]:
		await t.click(e[1])
		await t.idle()
		t.check("%s abreißen" % e[0], _basins(t) == n0 - 1, "%d -> %d" % [n0, _basins(t)])
		await t.shot("werk_ohne_" + str(e[0]).to_lower())
		if e[0] == "Einlaufkanal":
			await t.undo()
			t.check("%s: Strg+Z" % e[0], _basins(t) == n0, _basins(t))
	var state: Array = [t.map.segments.size(), t.map.greenery_objects.size()]
	await t.click(RIVER)
	await t.idle()
	var same: bool = state == [t.map.segments.size(), t.map.greenery_objects.size()]
	t.check("Klick auf die Vela reißt nichts anderes ab", same and _basins(t) == n0 - 1)
	await _leave(t)
	await t.choose("water")
	var w: Object = t.input.water
	await t.key(KEY_1 + BuildWater.NAMES.find("Hafenbecken") as Key, true)
	var kind: String = BuildWater.NAMES[w.mode]
	t.check("Wasser: Umschalt+Ziffer wählt Hafenbecken", kind == "Hafenbecken", kind)
	for p: Vector2 in DUG:
		await t.click(p)
	await t.key(KEY_ENTER)
	await t.idle()
	t.check("Kanal neu graben", _basins(t) == n0, _basins(t))
	await t.shot("werk_kanal_neu")
	await _leave(t)
	while t.bm.history.can_undo():
		await t.undo()
	t.check("Kanal: alles zurück", _basins(t) == n0, _basins(t))


static func _tree(t: Object) -> Vector2:
	for o: Dictionary in t.map.greenery_objects:
		var p := Vector2(float(o["x"]), float(o["z"]))
		if str(o["key"]).begins_with("baeume/") and p.distance_to(Vector2(1200, 1100)) < 150.0:
			return p
	return Vector2.ZERO


static func _trees(t: Object) -> void:
	var at := _tree(t)
	var n0: int = t.map.greenery_objects.size()
	await t.key(KEY_X)
	await t.key(KEY_4, true)
	await t.click(at)
	await t.idle()
	t.check("Bäume im Kreis entfernen", t.map.greenery_objects.size() < n0)
	await t.shot("werk_baeume_weg")
	await t.undo()
	t.check("Bäume: Strg+Z", t.map.greenery_objects.size() == n0)
	await _leave(t)
	await t.choose("green")
	await t.key(KEY_1, true)
	await t.click(at + Vector2(3, 2))
	await t.idle()
	var n1: int = t.map.greenery_objects.size()
	t.check("Baum pflanzen", n1 == n0 + 1, "%d -> %d" % [n0, n1])
	await _leave(t)


## Saves the one tree more with Ctrl+S, plants another, loads the map: only the saved one is there.
static func _reload(t: Object) -> void:
	var before := _state(t)
	await t.key(KEY_S, false, true)
	await t.frames(30)
	var file := TestKarte.dir().path_join(MapData.FILE)
	t.check("Strg+S schreibt die Karte", FileAccess.file_exists(file), file)
	t.bm.get("maps").session.load_into_game("testkarte")
	await t.frames(120)
	t.bm = null
	while t.bm == null or not t.bm.is_node_ready() or not t.bm.roads.store.is_ready():
		await t.process_frame
		if t.current_scene != null:
			t.bm = t.current_scene.get_node_or_null("BuildMode")
	t.dock = t.bm.dock
	t.map = t.bm.map
	t.input = t.bm.input_handler
	await t.idle()
	t.check("Nach dem Laden alles gleich", _state(t) == before, "%s / %s" % [before, _state(t)])
	await t.aim(INLET, 260.0)
	await t.idle()
	await t.shot("werk_geladen")


static func _state(t: Object) -> Array:
	var m: Object = t.map
	return [
		m.segments.size(),
		m.nodes.size(),
		m.buildings_placed.size(),
		m.greenery_objects.size(),
		_basins(t)
	]
