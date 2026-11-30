class_name BuildRoads
extends RefCounted
## Straßenbau im Bau-Modus: verbindet [RoadTool], [RoadEditor], [RoadStore], Vorschau, Leiste,
## Fernstufe und 2D-Plan. Der [BuildMode] reicht Eingaben herein und Kartenänderungen raus.

signal save_done(ok: bool, path: String)
## Die Karte hat noch keinen Ordnernamen; das Menü soll „Speichern unter“ öffnen.
signal need_name

## Ruhezeit nach der letzten Änderung, bevor das Spurnetz vorbereitet wird, in ms.
const LIFE_IDLE_MS := 2000

var tool := RoadTool.new()
var editor := RoadEditor.new()
var store := RoadStore.new()
var bar := RoadBar.new()
var active := false
## Dauer des letzten Spurnetz-Neubaus in ms.
var lanes_ms := 0.0

var _map: MapData
var session: MapSession
var _scene: Node3D
var _life: CityLife
var _far: FarStreets
var plans: Array[BuildPlan] = []
var _life_edits := 0
var _graph: StreetGraph
var _graph_task := -1
var _graph_edits := -1
## Anzahl der Straßenänderungen (ohne Gelände), für die [member _graph] gebaut wurde.
var _graph_roads := -1
## Stand und Zeit der letzten Änderung (für das Vorbereiten des Spurnetzes im Leerlauf).
var _seen_stamp := -1
var _seen_ms := 0
var _label := RoadLabel.new()
## Vor [method setup] zu setzen: Oberfläche und 2D-Pläne.
var layer: CanvasLayer


func setup(
	map: MapData, scene: Node3D, life: CityLife, history: BuildHistory, far: FarStreets
) -> void:
	_map = map
	_scene = scene
	_life = life
	_far = far
	store.name = "RoadStore"
	scene.add_child(store)
	store.adopt(scene.get_node("Streets") as StreetBuilder)
	var prov := RoadProvisional.new()
	scene.add_child(prov)
	var preview := RoadPreview.new()
	scene.add_child(preview)
	editor.setup(map, history, store, prov)
	editor.rebuilt.connect(_on_rebuilt)
	life.road.use_store(store, editor)
	var city := scene.get_node("Buildings") as CityBuildings
	tool.editor = editor
	tool.preview = preview
	tool.label = _label
	tool.houses = city.placements
	tool.kit = city.kit
	tool.hider = BuildingHider.new()
	tool.hider.setup(city)
	layer.add_child(_label)
	bar.visible = false
	bar.mode_selected.connect(func(m: int) -> void: tool.set_mode(m as RoadTool.Mode))
	bar.class_selected.connect(tool.set_class)
	bar.spacing_changed.connect(func(v: float) -> void: tool.grid_spacing = v)
	bar.save_pressed.connect(save)


## Fernstufe der Straßen auf dem Gelände zeichnen (null = flach).
func set_far_ground(g: GroundHeight) -> void:
	_far.ground = g


func set_active(on: bool) -> void:
	active = on
	bar.visible = on
	if not on:
		tool.cancel()


## true, wenn Straßenkacheln stehen und kein Graph mehr im Hintergrund rechnet.
func is_settled() -> bool:
	var graph_done := _graph_task < 0 or WorkerThreadPool.is_task_completed(_graph_task)
	return store.is_ready() and graph_done and not editor.is_busy()


## Jeden Frame: Zerlegung abschließen, fertige Hintergrundjobs einsetzen.
func process() -> void:
	store.poll()
	editor.process()
	if _graph == null and _graph_task < 0 and store.is_ready():
		prepare_graph()  # früh vorbereiten: spätere Geländeänderungen ziehen nur Höhen nach
	if _graph_task >= 0 and _graph_edits != editor.life_stamp() and not editor.is_busy():
		prepare_graph()
	_prepare_life_when_idle()


## Spurnetz im Leerlauf vorbereiten: 2 s nach der letzten Änderung, Graph fertig, keine Taste
## gedrückt. Dann braucht der Wechsel ins Spielen kaum noch Zeit.
func _prepare_life_when_idle() -> void:
	var stamp := editor.life_stamp()
	if stamp != _seen_stamp:
		_seen_stamp = stamp
		_seen_ms = Time.get_ticks_msec()
	if (
		stamp == _life_edits
		or editor.is_busy()
		or _graph_task < 0
		or _graph_edits != stamp
		or not WorkerThreadPool.is_task_completed(_graph_task)
		or Time.get_ticks_msec() - _seen_ms < LIFE_IDLE_MS
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	):
		return
	rebuild_life()


## Zeiger bewegt ([world] schon auf dem Boden).
func motion(world: Vector2, shift: bool, height: float, screen: Vector2) -> void:
	if active and store.is_ready():
		tool.motion(world, shift, height, screen)


## Eingabe der Werkzeuge; true, wenn behandelt.
func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			return tool.press()
		if mb.button_index == MOUSE_BUTTON_RIGHT and tool.is_drawing():
			tool.cancel()
			return true
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_ESCAPE and tool.is_drawing():
			tool.cancel()
			return true
		var i := key.physical_keycode - KEY_1
		if i >= 0 and i < RoadBar.MODES.size() and not key.ctrl_pressed:
			bar.select_mode(int(RoadBar.MODES[i][0]))
			return true
	return false


func restore(state: Dictionary) -> void:
	editor.restore(state)
	tool.sync_houses(_map)


func _on_rebuilt(tiles: Array, _lines: Array) -> void:
	if not editor.is_busy():
		prepare_graph()
	_far.rebuild_tiles(_map, tiles)
	for p: BuildPlan in plans:
		if p != null:  # beim Start (Gelände unter der Karte) noch nicht angelegt
			p.refresh()


## Speichert die offene Karte über die Sitzung; ohne Kennung folgt „Speichern unter“.
func save() -> void:
	if session != null:
		if session.save():
			bar.set_status("gespeichert")
			save_done.emit(true, MapLibrary.user_dir(session.map_id))
			return
		if session.map_id.is_empty():
			need_name.emit()
			bar.set_status("Bitte Namen wählen")
			return
	elif _map != null:
		var n := MapStore.user_dir(_safe_name(_map.map_name))
		var ok := MapStore.save_map(_map, n)
		bar.set_status("gespeichert" if ok else "Speichern fehlgeschlagen")
		save_done.emit(ok, n)
		return
	bar.set_status("Speichern fehlgeschlagen")
	save_done.emit(false, "")


static func _safe_name(raw: String) -> String:
	var out := ""
	for ch: String in raw.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return out.substr(0, 40) if not out.is_empty() else "karte"


## Beenden: alle Hintergrundaufgaben abwarten (genau einmal je Aufgabe).
func shutdown() -> void:
	if editor != null:
		editor.shutdown()
	if _graph_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_graph_task)
		_graph_task = -1


## Straßengraph im Hintergrund vorbereiten (nach jeder fertigen Änderung gestartet).
func prepare_graph() -> void:
	if _graph_task >= 0:
		if not WorkerThreadPool.is_task_completed(_graph_task):
			return
		WorkerThreadPool.wait_for_task_completion(_graph_task)
	_graph_edits = editor.life_stamp()
	var plan := editor.plan
	# Nur das Gelände hat sich geändert: Form bleibt, Höhen werden nachgezogen (schnell).
	var base := _graph if _graph != null and _graph_roads == editor.edits else null
	_graph_roads = editor.edits
	_graph_task = WorkerThreadPool.add_task(
		func() -> void:
			_graph = GraphHeights.patched(base, plan) if base != null else StreetGraph.build(plan)
	)


## Ampeln, Spurnetz, Verkehr und Bürger neu bauen, falls sich das Netz geändert hat.
func rebuild_life() -> void:
	editor.process(true)
	if editor.life_stamp() == _life_edits:
		return
	var t0 := Time.get_ticks_usec()
	if _graph_task < 0 or _graph_edits != editor.life_stamp():
		prepare_graph()
	WorkerThreadPool.wait_for_task_completion(_graph_task)
	_graph_task = -1
	if _graph_edits != editor.life_stamp():
		_graph = StreetGraph.build(editor.plan)
		_graph_edits = editor.life_stamp()
		_graph_roads = editor.edits
	_life.rebuild_traffic(_graph, editor.plan)
	_life_edits = editor.life_stamp()
	lanes_ms = float(Time.get_ticks_usec() - t0) / 1000.0
