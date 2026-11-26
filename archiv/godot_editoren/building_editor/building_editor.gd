class_name BuildingEditor
extends Node3D
## Gebäude-Editor (Hauptmenü „Gebäude platzieren“): Modelle aus dem Katalog auf
## das Straßennetz setzen. Gebäude rasten an der nächsten Straße ein
## ([BuildingSnap]); auf Straße oder Nachbarn ragende Lagen sind rot und lassen
## sich nicht setzen. Jede Änderung landet sofort in `street_plan.buildings.json`
## ([BuildingOverrides]), die [CityBuildings] beim Stadtbau mit Vorrang liest.

const PLAN := "res://resources/city/street_plan.json"

var _streets: StreetBuilder
var _cam: EditorCamera
var _hud: EditorHud
var _placed: Node3D
var _ghost: MeshInstance3D
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D
var _store: PlacementStore
var _bands: Array[BuildingSnap.Band] = []
var _key := ""
var _keys: Array[String] = []
var _turn := 0.0
var _fill := false
var _drag_from: Variant = null
var _hover: Dictionary = {}
## Letzte Mausposition (Viewport) aus den Eingabe-Ereignissen.
var _mouse := Vector2.ZERO


func _ready() -> void:
	_setup_world()
	_streets = StreetBuilder.new()
	_streets.name = "Streets"
	add_child(_streets)
	_bands = BuildingSnap.bands_of(_streets.graph)
	_store = PlacementStore.new(BuildingAssets.rect)
	_store.load_from(BuildingOverrides.path_for(PLAN))
	_placed = Node3D.new()
	add_child(_placed)
	_setup_ghost()
	_setup_hud()
	_refresh()


func _setup_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT_SKY
	env.environment.ambient_light_energy = 1.5
	env.environment.glow_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = NeonPalette.MOON
	add_child(sun)
	_cam = EditorCamera.new()
	add_child(_cam)
	_cam.current = true


func _setup_ghost() -> void:
	_ok_mat = _ghost_mat(NeonPalette.SIGNAL_GREEN)
	_bad_mat = _ghost_mat(NeonPalette.SIGNAL_RED)
	_ghost = MeshInstance3D.new()
	_ghost.visible = false
	add_child(_ghost)


func _ghost_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = EditorHud.new()
	layer.add_child(_hud)
	_hud.catalog.selection_changed.connect(_on_selection)
	_hud.tool_changed.connect(func(fill: bool) -> void: _fill = fill)
	_hud.undo_pressed.connect(_undo)
	_hud.back_pressed.connect(_back)


func _on_selection(keys: Array[String]) -> void:
	_keys = keys
	_key = keys[0] if not keys.is_empty() else ""
	_ghost.mesh = BuildingAssets.near_mesh(_key) if _key != "" else null
	_update_ghost()


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_mouse = motion.position
		_update_ghost()
		if _drag_from != null:
			_hud.show_rect(_drag_from, _mouse)
	var mb := event as InputEventMouseButton
	if mb != null:
		_on_mouse_button(mb)
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		_on_key(key)


func _on_mouse_button(mb: InputEventMouseButton) -> void:
	_mouse = mb.position
	var at := _mouse
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if _fill:
			if mb.pressed:
				_drag_from = at
			elif _drag_from != null:
				_fill_area(_drag_from, at)
				_drag_from = null
				_hud.hide_rect()
		elif mb.pressed:
			_place()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		var p: Variant = _cam.ground_point(at)
		if p != null and _store.remove_at(p):
			_changed("Gebäude entfernt")


func _on_key(key: InputEventKey) -> void:
	if key.physical_keycode == KEY_R:
		_turn = BuildingSnap.rotate_step(_turn)
		_update_ghost()
	elif key.physical_keycode == KEY_Z and key.is_command_or_control_pressed():
		_undo()
	elif key.physical_keycode == KEY_ESCAPE:
		_back()
	elif key.physical_keycode == KEY_SHIFT:
		_update_ghost()


## Lage unter der Maus: {"pos", "rot", "free"}; leer ohne Modell/Boden.
func _pose() -> Dictionary:
	if _key == "" or _fill:
		return {}
	var p: Variant = _cam.ground_point(_mouse)
	if p == null:
		return {}
	var rect := _store.rect_of(_key)
	var s := {"pos": BuildingSnap.snap_to_grid(p), "rot": _turn}
	if Input.is_key_pressed(KEY_SHIFT):
		s["free"] = BuildingSnap.is_free(
			BuildingSnap.footprint(s["pos"], _turn, rect), _bands, _store.polys
		)
	else:
		s = BuildingSnap.snap_free(p, rect, _bands, _store.polys, _turn)
	return s


func _update_ghost() -> void:
	_hover = _pose()
	_ghost.visible = not _hover.is_empty()
	if _hover.is_empty():
		return
	var pos: Vector2 = _hover["pos"]
	_ghost.transform = BuildingOverrides.transform_of(
		{"x": pos.x, "z": pos.y, "rot": _hover["rot"]}
	)
	_ghost.material_override = _ok_mat if _hover["free"] else _bad_mat


func _place() -> void:
	if _hover.is_empty():
		return
	if not _hover["free"]:
		_hud.set_status("Hier nicht: ragt auf die Straße oder in ein Gebäude")
		return
	var pos: Vector2 = _hover["pos"]
	var e: Dictionary = {"key": _key, "x": pos.x, "z": pos.y, "rot": _hover["rot"]}
	_store.add([e] as Array[Dictionary])
	_changed("%s gesetzt" % BuildingCatalog.label_of(_key))


func _fill_area(a: Vector2, b: Vector2) -> void:
	if _keys.is_empty():
		_hud.set_status("Erst im Katalog Modelle wählen")
		return
	var area := PackedVector2Array()
	for c: Vector2 in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]:
		var p: Variant = _cam.ground_point(c)
		if p == null:
			return
		area.append(p)
	var rects := {}
	for k: String in _keys:
		rects[k] = _store.rect_of(k)
	var taken := _store.polys.duplicate()
	var out := BuildingSnap.fill(area, _keys, rects, _bands, taken)
	_store.add(out)
	_changed("Aufgefüllt: %d Gebäude" % out.size())


func _undo() -> void:
	if _store.undo():
		_changed("Rückgängig")


func _changed(msg: String) -> void:
	var ok := _store.save_to(BuildingOverrides.path_for(PLAN))
	_refresh()
	_hud.set_status(msg + (" · gespeichert" if ok else " · SPEICHERN FEHLGESCHLAGEN"))
	_update_ghost()


## Gesetzte Gebäude neu anzeigen: je Modell ein MultiMesh (ein Draw Call je Material).
func _refresh() -> void:
	for c: Node in _placed.get_children():
		c.queue_free()
	var by_key := {}
	for e: Dictionary in _store.entries:
		if not by_key.has(e["key"]):
			by_key[e["key"]] = []
		(by_key[e["key"]] as Array).append(BuildingOverrides.transform_of(e))
	for key: String in by_key:
		var xfs: Array = by_key[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BuildingAssets.near_mesh(key)
		mm.instance_count = xfs.size()
		for i: int in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		_placed.add_child(inst)
	_hud.set_status("%d Gebäude von Hand gesetzt" % _store.entries.size())


func _back() -> void:
	if not SceneRouter.is_busy():
		SceneRouter.go_to(SceneRouter.MAIN_MENU)
