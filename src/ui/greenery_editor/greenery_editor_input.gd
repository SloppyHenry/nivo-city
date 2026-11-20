class_name GreeneryEditorInput
extends GreeneryEditorCore
## Eingabe, Zeichnen und Setzen/Löschen.


func _ready() -> void:
	pass


func _on_tool_changed(tool: String) -> void:
	_tool = tool
	if _drawing and (tool == "set" or tool == "delete"):
		_cancel_drawing()
	_update_ghost()


func _on_selection(keys: Array[String]) -> void:
	_keys = keys
	if not keys.is_empty():
		_ghost_key = keys[0]
	_new_ghost_values()
	_update_ghost()


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_mouse = motion.position
		_update_ghost()
	var mb := event as InputEventMouseButton
	if mb != null:
		_on_mouse_button(mb)
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		_on_key(key)


func _on_mouse_button(mb: InputEventMouseButton) -> void:
	_mouse = mb.position
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if _tool == "set":
			if mb.pressed:
				_place()
		elif _tool == "delete":
			if mb.pressed:
				var p: Variant = _cam.ground_point(_mouse)
				if p != null:
					_delete_at(p)
		elif _tool == "area" or _tool == "line":
			if mb.pressed:
				if mb.double_click and _drawing:
					_close_shape()
				elif not _drawing:
					_start_drawing()
					_add_draw_point()
				else:
					_add_draw_point()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		var p: Variant = _cam.ground_point(_mouse)
		if p != null:
			_delete_at(p)


func _on_key(key: InputEventKey) -> void:
	if key.physical_keycode == KEY_R:
		_ghost_rot = fposmod(_ghost_rot + 45.0, 360.0)
		_update_ghost()
	elif key.physical_keycode == KEY_Z and key.is_command_or_control_pressed():
		_undo()
	elif key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
		if _drawing:
			_close_shape()
	elif key.physical_keycode == KEY_ESCAPE:
		if _drawing:
			_cancel_drawing()
		elif _draft_area == null:
			_back()


func _start_drawing() -> void:
	_drawing = true
	_draw_shape = "polygon" if _tool == "area" else "line"
	_draw_points = PackedVector2Array()
	_draw_line.visible = true


func _add_draw_point() -> void:
	var p: Variant = _cam.ground_point(_mouse)
	if p == null:
		return
	if _draw_points.size() > 0 and _draw_points[_draw_points.size() - 1].distance_to(p) < 0.1:
		return
	_draw_points.append(p)
	_update_draw_line()


func _update_draw_line() -> void:
	var imm := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NEON_CYAN
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var has_any := false
	var verts := PackedVector3Array()
	for i: int in _draw_points.size():
		if i + 1 < _draw_points.size():
			var a := _draw_points[i]
			var b := _draw_points[i + 1]
			verts.append(Vector3(a.x, 0.05, a.y))
			verts.append(Vector3(b.x, 0.05, b.y))
			has_any = true
	if not verts.is_empty():
		imm.surface_begin(Mesh.PRIMITIVE_LINES)
		for v: Vector3 in verts:
			imm.surface_add_vertex(v)
		imm.surface_end()
	_draw_line.mesh = imm
	_draw_line.material_override = mat
	_draw_line.visible = true


func _close_shape() -> void:
	var need := 3 if _draw_shape == "polygon" else 2
	if _draw_points.size() < need:
		_cancel_drawing()
		_hud.set_status("Zu wenige Punkte")
		return
	var area := GreeneryGenerator.default_area(_preset)
	area["shape"] = _draw_shape
	area["points"] = []
	for pp: Vector2 in _draw_points:
		(area["points"] as Array).append([pp.x, pp.y])
	area["seed"] = _place_rng.randi()
	_draft_area = area
	_cancel_drawing()
	_update_draft()
	_hud.set_status("Entwurf erstellt")


func _cancel_drawing() -> void:
	_drawing = false
	_draw_points = PackedVector2Array()
	_draw_line.mesh = null
	_draw_line.visible = false


func _place() -> void:
	if _keys.is_empty():
		_hud.set_status("Erst im Katalog ein Modell wählen")
		return
	var p: Variant = _cam.ground_point(_mouse)
	if p == null:
		return
	if not _mask.is_free(p, 0.5):
		_hud.set_status("Hier nicht: Straße oder Gebäude")
		return
	var key := _keys[0]
	if _keys.size() > 1:
		key = _keys[_place_rng.randi_range(0, _keys.size() - 1)]
	var obj := {
		"key": key,
		"x": p.x,
		"z": p.y,
		"rot": _ghost_rot,
		"scale": _ghost_scale,
	}
	_store.add_object(obj)
	_new_ghost_values()
	_changed("%s gesetzt" % GreeneryCatalog.label_of(key))


func _delete_at(p: Vector2) -> void:
	if _store.remove_near(p):
		_changed("Entfernt")
	else:
		_hud.set_status("Nichts in der Nähe")


func _update_ghost() -> void:
	if _tool != "set" or _keys.is_empty() or _ghost_key.is_empty():
		_ghost.visible = false
		return
	var p: Variant = _cam.ground_point(_mouse)
	if p == null:
		_ghost.visible = false
		return
	var free := _mask.is_free(p, 0.5)
	_ghost.mesh = BuildingAssets.near_mesh(_ghost_key)
	_ghost.transform = GreeneryGenerator.to_transform(
		{"x": p.x, "z": p.y, "rot": _ghost_rot, "scale": _ghost_scale}
	)
	_ghost.material_override = _ok_mat if free else _bad_mat
	_ghost.visible = true
