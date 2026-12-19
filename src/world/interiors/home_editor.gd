class_name HomeEditor
extends Node
## Sims-style apartment furnishing editor controller.
## Triggered by looking at the wall picture/panel inside your apartment and pressing F / E.
## Sends every change to the server (`action_requested`) so all players see the exact same room.

signal action_requested(action: Dictionary)
signal closed

const ROOM_LABELS: Dictionary = {
	"innen/wohnen/einzimmer": "Einzimmer",
	"innen/wohnen/wg_zimmer": "WG-Zimmer",
	"innen/wohnen/loft": "Loft",
	"innen/wohnen/penthouse": "Penthouse",
}

var active := false
var _room: InteriorRoom = null
var _avatar: AvatarController = null
var _hud: CanvasLayer = null
var _cam: HomeEditorCamera = null
var _visuals: HomeEditorVisuals = null
var _ui: HomeEditorUi = null
var _defs: Dictionary = {}
var _state: Dictionary = {}
var _cash := 0
var _room_size := Vector2(5.0, 7.0)
var _room_h := 2.6
var _grid_on := true

## Currently placed catalog part id ("" = select/move mode).
var _placing_teil := ""
## Selected existing piece uid ("" = none).
var _selected_uid := ""
var _rot := 0
var _wall_y := 1.5
var _color := "standard"
const WALL_VIEWS: Array[float] = [1.0, 0.5, 0.1]

var _last_pos := Vector3.ZERO
var _last_wand := ""
var _last_valid := false
var _orig_pos := Vector3.ZERO
var _orig_rot := 0
var _wall_view_idx := 0
var _wall_mode := ""
var _wall_door := ""
var _wall_start: Variant = null
var _wall_end := Vector2.ZERO
var _selected_wall_uid := ""


func open(
	room: InteriorRoom, avatar: AvatarController, hud: CanvasLayer, state: Dictionary, cash: int
) -> void:
	if active or room == null or hud == null:
		return
	active = true
	_room = room
	_avatar = avatar
	_hud = hud
	_state = state.duplicate(true)
	_cash = cash
	_load_defs()
	_read_room_dims()
	_room.set_ceiling_visible(false)
	if _avatar != null and _avatar.body != null:
		_avatar.body.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cam = HomeEditorCamera.new()
	_room.add_child(_cam)
	_cam.setup(_room, _room_size)
	_cam.make_current()
	_visuals = HomeEditorVisuals.new()
	_room.add_child(_visuals)
	_visuals.configure_grid(_room_size, HomeEditorSnap.FLOOR_Y)
	_ui = HomeEditorUi.new()
	_ui.item_selected.connect(_on_item_selected)
	_ui.surface_selected.connect(_on_surface_selected)
	_ui.color_selected.connect(_on_color_selected)
	_ui.grid_toggled.connect(_set_grid)
	_ui.wall_view_cycled.connect(_cycle_wall_view)
	_ui.wall_tool_selected.connect(_set_wall_tool)
	_ui.zoom_stepped.connect(_cam.zoom_step)
	_ui.camera_turn_pressed.connect(_cam.turn)
	_ui.camera_reset_pressed.connect(_cam.reset_view)
	_ui.rotate_pressed.connect(_rotate_active)
	_ui.sell_pressed.connect(_sell_selected)
	_ui.close_pressed.connect(close)
	_hud.add_child(_ui)
	_wall_view_idx = 0
	HomeFurnishing.apply_wall_cut(_room, 1.0, _room_h)
	_refresh_ui()


func close() -> void:
	if not active:
		return
	active = false
	_placing_teil = ""
	_selected_uid = ""
	_selected_wall_uid = ""
	_wall_mode = ""
	_wall_door = ""
	_wall_start = null
	if _room != null:
		_room.set_ceiling_visible(true)
		HomeFurnishing.apply_wall_cut(_room, 1.0, _room_h)
	if _avatar != null:
		if _avatar.body != null:
			_avatar.body.visible = true
		if _avatar.camera != null:
			_avatar.camera.make_current()
	if _cam != null:
		_cam.queue_free()
		_cam = null
	if _visuals != null:
		_visuals.queue_free()
		_visuals = null
	if _ui != null:
		_ui.queue_free()
		_ui = null
	closed.emit()


func show_error(text: String) -> void:
	if _ui != null:
		_ui.show_toast(text, true)


func _unhandled_input(event: InputEvent) -> void:
	if not active or _cam == null:
		return
	if _handle_key(event as InputEventKey):
		get_viewport().set_input_as_handled()
		return
	if _cam.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_update_preview((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		_handle_click(event as InputEventMouseButton)


func _handle_key(key: InputEventKey) -> bool:
	if key == null or not key.pressed or key.echo:
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if key.physical_keycode == KEY_ESCAPE:
			focus.release_focus()
			return true
		return false
	match key.physical_keycode:
		KEY_ESCAPE:
			_on_escape()
		KEY_Q:
			_cam.turn(-90.0)
		KEY_E:
			_cam.turn(90.0)
		KEY_R:
			_rotate_active()
		KEY_UP, KEY_PAGEUP:
			_step_height(0.1)
		KEY_DOWN, KEY_PAGEDOWN:
			_step_height(-0.1)
		KEY_G:
			_set_grid(not _grid_on)
		KEY_V:
			_cycle_wall_view()
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			_cam.zoom_step(-1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_cam.zoom_step(1)
		KEY_DELETE, KEY_BACKSPACE:
			_sell_selected()
		_:
			return false
	return true


func _rotate_active() -> void:
	if _wall_mode == "tuer" or _wall_mode == "fenster":
		_rot = posmod(_rot + 1, 4)
		_update_preview(get_viewport().get_mouse_position())
	elif _last_wand.is_empty():
		_rot = posmod(_rot + 1, 4)
		_apply_live_move_or_preview()


func _set_grid(on: bool) -> void:
	_grid_on = on
	if _visuals != null:
		_visuals.set_grid_visible(_grid_on)
	if _ui != null:
		_ui.show_toast("Raster: AN" if _grid_on else "Raster: AUS")


func _cycle_wall_view() -> void:
	_wall_view_idx = (_wall_view_idx + 1) % WALL_VIEWS.size()
	var ratio := WALL_VIEWS[_wall_view_idx]
	HomeFurnishing.apply_wall_cut(_room, ratio, _room_h)
	var pct := roundi(ratio * 100.0)
	if _ui != null:
		_ui.set_wall_view_label(pct)
		_ui.show_toast("Wände: %d%%" % pct)


func _set_wall_tool(mode: String, door_id: String) -> void:
	_wall_mode = mode
	_wall_door = door_id
	_wall_start = null
	_selected_uid = ""
	_selected_wall_uid = ""
	if not mode.is_empty():
		_placing_teil = ""
	if _visuals != null:
		_visuals.hide_ghost()
	if _ui == null or mode.is_empty():
		return
	if mode == "abriss":
		_ui.show_toast("Wand abreißen: eigene Wand anklicken oder Bereich auf Innenwand ziehen")
	elif mode == "tuer":
		_ui.show_toast(
			"Tür einsetzen: klicken zum Platzieren · R zum Drehen (%s/m)" % UiFormat.money(45)
		)
	elif mode == "fenster":
		_ui.show_toast(
			"Fenster einsetzen: klicken zum Platzieren · R zum Drehen (%s/m)" % UiFormat.money(40)
		)
	elif mode == "halb":
		_ui.show_toast("Halbhohe Wand: Start- und Endpunkt klicken (%s/m)" % UiFormat.money(15))
	else:
		_ui.show_toast("Hohe Wand: Start- und Endpunkt klicken (%s/m)" % UiFormat.money(25))


func _on_escape() -> void:
	if _wall_start != null:
		_wall_start = null
		_visuals.hide_ghost()
		return
	if (
		not _placing_teil.is_empty()
		or not _selected_uid.is_empty()
		or not _selected_wall_uid.is_empty()
	):
		var node := _selected_node()
		if node != null:
			node.position = _orig_pos
			node.rotation.y = _orig_rot * PI * 0.5
		_placing_teil = ""
		_selected_uid = ""
		_selected_wall_uid = ""
		_visuals.hide_ghost()
		_refresh_ui()
	else:
		close()


func _step_height(delta: float) -> void:
	_wall_y = clampf(_wall_y + delta, HomeEditorSnap.WALL_MIN_Y, _room_h - 0.3)
	_apply_live_move_or_preview()


func _handle_click(mb: InputEventMouseButton) -> void:
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not _wall_mode.is_empty():
		_click_wall_draw(mb.position)
		return
	if not _placing_teil.is_empty():
		_update_preview(mb.position)
		if _last_valid:
			_commit_place()
	elif not _selected_uid.is_empty():
		_update_preview(mb.position)
		if _last_valid:
			_commit_move()
	else:
		_pick_at(mb.position)


func _click_wall_draw(screen: Vector2) -> void:
	if _wall_mode == "abriss":
		var ray_o := _room.to_local(_cam.project_ray_origin(screen))
		var ray_d := (_room.global_basis.inverse() * _cam.project_ray_normal(screen)).normalized()
		var custom_uid := _pick_custom_wall(ray_o, ray_d)
		if not custom_uid.is_empty():
			action_requested.emit({"art": "wand_entfernen", "uid": custom_uid})
			return
	var pt: Variant = _wall_grid_point(screen)
	if pt == null:
		return
	if _wall_mode == "tuer" or _wall_mode == "fenster":
		_place_opening(pt as Vector2)
		return
	if _wall_start == null:
		_wall_start = pt as Vector2
		_wall_end = _wall_start
		_visuals.show_wall_preview(
			_wall_start, _wall_end, _preview_wall_h(), WALL_VIEWS[_wall_view_idx]
		)
		return
	var a: Vector2 = _wall_start
	var b := _axis_lock(a, pt as Vector2)
	_wall_start = null
	_visuals.hide_ghost()
	if _wall_mode == "abriss":
		action_requested.emit({"art": "wand_abreissen", "x0": a.x, "z0": a.y, "x1": b.x, "z1": b.y})
		_visuals.pulse(Vector3((a.x + b.x) * 0.5, HomeEditorSnap.FLOOR_Y, (a.y + b.y) * 0.5), true)
	elif a.distance_to(b) >= 0.45:
		(
			action_requested
			. emit(
				{
					"art": "wand_bauen",
					"wand_art": _wall_mode,
					"tuer": _wall_door,
					"x0": a.x,
					"z0": a.y,
					"x1": b.x,
					"z1": b.y,
				}
			)
		)
		_visuals.pulse(Vector3((a.x + b.x) * 0.5, HomeEditorSnap.FLOOR_Y, (a.y + b.y) * 0.5), false)


func _place_opening(center: Vector2) -> void:
	var def: Dictionary = _defs.get(_wall_door, {})
	var raw_w := float(def.get("breite", 1.0))
	var half := 1.0 if raw_w > 1.4 else (0.75 if raw_w > 1.05 else 0.5)
	var hx := _room_size.x * 0.5
	var hz := _room_size.y * 0.5
	var horiz := _rot % 2 == 0
	var cx := clampf(center.x, -hx + (half if horiz else 0.0), hx - (half if horiz else 0.0))
	var cz := clampf(center.y, -hz + (0.0 if horiz else half), hz - (0.0 if horiz else half))
	var x0 := cx - half if horiz else cx
	var x1 := cx + half if horiz else cx
	var z0 := cz if horiz else cz - half
	var z1 := cz if horiz else cz + half
	(
		action_requested
		. emit(
			{
				"art": "wand_bauen",
				"wand_art": _wall_mode,
				"tuer": _wall_door,
				"x0": x0,
				"z0": z0,
				"x1": x1,
				"z1": z1,
			}
		)
	)
	_visuals.pulse(Vector3(cx, HomeEditorSnap.FLOOR_Y, cz), false)


func _preview_wall_h() -> float:
	return 1.15 if _wall_mode == "halb" else _room_h


func _wall_grid_point(screen: Vector2) -> Variant:
	var hit: Variant = _cam.plane_hit(screen, _room.global_position.y + HomeEditorSnap.FLOOR_Y)
	if not hit is Vector3:
		return null
	var p := _room.to_local(hit as Vector3)
	var step := 0.5 if _grid_on else 0.25
	var hx := _room_size.x * 0.5
	var hz := _room_size.y * 0.5
	var gx := snappedf(p.x + hx, step) - hx
	var gz := snappedf(p.z + hz, step) - hz
	return Vector2(clampf(gx, -hx, hx), clampf(gz, -hz, hz))


static func _axis_lock(a: Vector2, b: Vector2) -> Vector2:
	return Vector2(b.x, a.y) if absf(b.x - a.x) >= absf(b.y - a.y) else Vector2(a.x, b.y)


func _update_preview(screen: Vector2, show_visual: bool = true) -> void:
	if not _wall_mode.is_empty():
		if _wall_mode == "tuer" or _wall_mode == "fenster":
			var pt: Variant = _wall_grid_point(screen)
			if pt != null and show_visual:
				var p := pt as Vector2
				var y := HomeEditorSnap.FLOOR_Y + (0.95 if _wall_mode == "fenster" else 0.0)
				_visuals.show_ghost(_wall_door, Vector3(p.x, y, p.y), _rot % 2, true, true)
			return
		if _wall_start != null:
			var pt: Variant = _wall_grid_point(screen)
			if pt != null:
				_wall_end = _axis_lock(_wall_start as Vector2, pt as Vector2)
				_visuals.show_wall_preview(
					_wall_start as Vector2, _wall_end, _preview_wall_h(), WALL_VIEWS[_wall_view_idx]
				)
		return
	var teil := _active_teil()
	if teil.is_empty():
		return
	var draw_ghost := show_visual and not _placing_teil.is_empty()
	var def: Dictionary = _defs.get(teil, {})
	if str(def.get("montage", "boden")) == "wand":
		var ray_o := _room.to_local(_cam.project_ray_origin(screen))
		var ray_d := (_room.global_basis.inverse() * _cam.project_ray_normal(screen)).normalized()
		var hit := HomeEditorSnap.snap_wall(
			ray_o, ray_d, def, _room_size, _room_h, _wall_y, _grid_on
		)
		_last_valid = not hit.is_empty()
		if _last_valid:
			_last_pos = hit["pos"]
			_wall_y = _last_pos.y
			_rot = int(hit["rot"])
			_last_wand = str(hit["wand"])
			_sync_active_visual(teil, def, draw_ghost)
		elif draw_ghost:
			_visuals.hide_ghost()
		return
	var world_hit: Variant = _cam.plane_hit(
		screen, _room.global_position.y + HomeEditorSnap.FLOOR_Y
	)
	_last_valid = world_hit is Vector3
	if _last_valid:
		_last_pos = HomeEditorSnap.snap_floor(
			_room.to_local(world_hit as Vector3), def, _rot, _room_size, _grid_on
		)
		_last_wand = ""
		_sync_active_visual(teil, def, draw_ghost)
	elif draw_ghost:
		_visuals.hide_ghost()


func _sync_active_visual(teil: String, def: Dictionary, draw_ghost: bool) -> void:
	if draw_ghost:
		_visuals.show_ghost(teil, _last_pos, _rot, true, true)
		return
	var node := _selected_node()
	if node != null:
		node.position = _last_pos
		node.rotation.y = _rot * PI * 0.5
		_visuals.show_selection(_last_pos, float(def.get("hoehe", 0.8)))


func _selected_node() -> Node3D:
	if _selected_uid.is_empty() or _room == null or _room.floor_node() == null:
		return null
	return _room.floor_node().get_node_or_null("Einrichtung/Moebel_%s" % _selected_uid) as Node3D


func _pick_at(screen: Vector2) -> void:
	var ray_o := _room.to_local(_cam.project_ray_origin(screen))
	var ray_d := (_room.global_basis.inverse() * _cam.project_ray_normal(screen)).normalized()
	_selected_wall_uid = ""
	var uid := HomeEditorSnap.pick_piece(ray_o, ray_d, _state.get("moebel", []), _defs)
	_selected_uid = uid
	if uid.is_empty():
		_selected_wall_uid = _pick_custom_wall(ray_o, ray_d)
		if _selected_wall_uid.is_empty():
			_visuals.hide_ghost()
		else:
			_ui.show_toast("Innenwand gewählt – Entf zum Abreißen")
	else:
		var p := _piece_by_uid(uid)
		_rot = int(p.get("rot", 0))
		_wall_y = float(p.get("y", 1.5))
		_color = str(p.get("farbe", "standard"))
		_orig_pos = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		_orig_rot = _rot
		_last_pos = _orig_pos
		_last_wand = str(p.get("wand", ""))
		_last_valid = true
		var def: Dictionary = _defs.get(str(p.get("teil", "")), {})
		_visuals.show_selection(_orig_pos, float(def.get("hoehe", 0.8)))
	_refresh_ui()


func _commit_place() -> void:
	(
		action_requested
		. emit(
			{
				"art": "setzen",
				"teil": _placing_teil,
				"x": _last_pos.x,
				"y": _last_pos.y,
				"z": _last_pos.z,
				"rot": _rot,
				"farbe": _color,
				"wand": _last_wand,
			}
		)
	)
	_visuals.pulse(_last_pos, false)


func _commit_move() -> void:
	(
		action_requested
		. emit(
			{
				"art": "bewegen",
				"uid": _selected_uid,
				"x": _last_pos.x,
				"y": _last_pos.y,
				"z": _last_pos.z,
				"rot": _rot,
				"farbe": _color,
				"wand": _last_wand,
			}
		)
	)
	_visuals.pulse(_last_pos, false)


func update_state(state: Dictionary, cash: int) -> void:
	_state = state.duplicate(true)
	_cash = cash
	if not _selected_uid.is_empty():
		_selected_uid = ""
		if _visuals != null:
			_visuals.hide_ghost()
	_refresh_ui()


func _sell_selected() -> void:
	if not _selected_wall_uid.is_empty():
		action_requested.emit({"art": "wand_entfernen", "uid": _selected_wall_uid})
		_selected_wall_uid = ""
		_visuals.hide_ghost()
		_refresh_ui()
		return
	if _selected_uid.is_empty():
		return
	var p := _piece_by_uid(_selected_uid)
	if not p.is_empty():
		_visuals.pulse(Vector3(float(p["x"]), float(p["y"]), float(p["z"])), true)
	action_requested.emit({"art": "entfernen", "uid": _selected_uid})
	_selected_uid = ""
	_visuals.hide_ghost()
	_refresh_ui()


func _pick_custom_wall(ray_o: Vector3, ray_d: Vector3) -> String:
	var best := ""
	var best_d := INF
	var h := _room_h * WALL_VIEWS[_wall_view_idx]
	for raw: Variant in _state.get("waende", []):
		if not raw is Dictionary:
			continue
		var w := raw as Dictionary
		var lo := Vector3(
			minf(float(w["x0"]), float(w["x1"])) - 0.12,
			HomeEditorSnap.FLOOR_Y,
			minf(float(w["z0"]), float(w["z1"])) - 0.12
		)
		var hi := Vector3(
			maxf(float(w["x0"]), float(w["x1"])) + 0.12,
			HomeEditorSnap.FLOOR_Y + h,
			maxf(float(w["z0"]), float(w["z1"])) + 0.12
		)
		var hit: Variant = AABB(lo, hi - lo).intersects_ray(ray_o, ray_d)
		if hit is Vector3 and ray_o.distance_squared_to(hit as Vector3) < best_d:
			best_d = ray_o.distance_squared_to(hit as Vector3)
			best = str(w["uid"])
	return best


func _on_item_selected(teil: String) -> void:
	_placing_teil = teil
	_selected_uid = ""
	_rot = 0
	_wall_y = 1.5
	_refresh_ui()


func _on_surface_selected(surface_id: String) -> void:
	action_requested.emit({"art": "oberflaeche", "oberflaeche": surface_id})


func _on_color_selected(farbe: String) -> void:
	_color = farbe
	if not _selected_uid.is_empty():
		var p := _piece_by_uid(_selected_uid)
		if not p.is_empty():
			(
				action_requested
				. emit(
					{
						"art": "bewegen",
						"uid": _selected_uid,
						"x": float(p["x"]),
						"y": float(p["y"]),
						"z": float(p["z"]),
						"rot": int(p.get("rot", 0)),
						"farbe": farbe,
						"wand": str(p.get("wand", "")),
					}
				)
			)


func _apply_live_move_or_preview() -> void:
	if not _selected_uid.is_empty():
		var node := _selected_node()
		if node != null:
			if not _last_wand.is_empty():
				_last_pos.y = _wall_y
			node.position = _last_pos
			node.rotation.y = _rot * PI * 0.5
			var def: Dictionary = _defs.get(_active_teil(), {})
			_visuals.show_selection(_last_pos, float(def.get("hoehe", 0.8)))
		return
	if not _placing_teil.is_empty() and _last_valid:
		_last_pos.y = _wall_y if not _last_wand.is_empty() else HomeEditorSnap.FLOOR_Y
		_visuals.show_ghost(_placing_teil, _last_pos, _rot, true, true)


func _active_teil() -> String:
	if not _placing_teil.is_empty():
		return _placing_teil
	if not _selected_uid.is_empty():
		return str(_piece_by_uid(_selected_uid).get("teil", ""))
	return ""


func _piece_by_uid(uid: String) -> Dictionary:
	for raw: Variant in _state.get("moebel", []):
		if raw is Dictionary and str((raw as Dictionary).get("uid", "")) == uid:
			return raw as Dictionary
	return {}


func _refresh_ui() -> void:
	if _ui == null:
		return
	var typ := str(_state.get("typ", HomeRules.DEFAULT_TYPE))
	var label := str(ROOM_LABELS.get(typ, "Wohnung"))
	_ui.set_status(_cash, label, (_state.get("moebel", []) as Array).size())
	_ui.set_selection(
		not _selected_uid.is_empty() or not _selected_wall_uid.is_empty(), _color, _active_teil()
	)


func _read_room_dims() -> void:
	if _room.model == null:
		return
	var meta: Dictionary = _room.model.room_meta
	var bw := float(meta.get("breite_m", 0.0))
	var td := float(meta.get("tiefe_m", 0.0))
	if bw > 0.4 and td > 0.4:
		_room_size = Vector2(snappedf(bw - 0.2, 0.5), snappedf(td - 0.2, 0.5))
	else:
		var zellen: Variant = meta.get("zellen")
		if zellen is Array and (zellen as Array).size() == 2:
			_room_size = Vector2(float(zellen[0]), float(zellen[1]))
	_room_h = float(meta.get("hoehe_raum_m", 2.6))


func _load_defs() -> void:
	if not _defs.is_empty():
		return
	for raw: Variant in HomeRules.catalog().get("moebel", []):
		if raw is Dictionary:
			_defs[str((raw as Dictionary)["id"])] = raw
