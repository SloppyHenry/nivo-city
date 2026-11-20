class_name GreeneryEditorTools
extends GreeneryEditorInput
## Rechteck (Fläche aufziehen) und Pinsel (beim Ziehen Objekte streuen).

## Abstand zwischen zwei Pinseltupfern (m).
const BRUSH_STEP := 3.0
## Streuradius um den Mauszeiger (m).
const BRUSH_RADIUS := 2.0

var _rect_from: Variant = null
var _brushing := false
var _brush_last: Variant = null
var _brush_batch: Array[Dictionary] = []


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_mouse = motion.position
		if _rect_from != null:
			_preview_rect()
		if _brushing:
			_brush_at()
	super._unhandled_input(event)


func _on_mouse_button(mb: InputEventMouseButton) -> void:
	if mb.button_index != MOUSE_BUTTON_LEFT or (_tool != "rect" and _tool != "brush"):
		super._on_mouse_button(mb)
		return
	_mouse = mb.position
	if _tool == "rect":
		if mb.pressed:
			_rect_from = _mouse
		elif _rect_from != null:
			_finish_rect()
	elif mb.pressed:
		if _keys.is_empty():
			_hud.set_status("Erst im Katalog Modelle wählen")
			return
		_brushing = true
		_brush_last = null
		_brush_batch.clear()
		_brush_at()
	else:
		_finish_brush()


func _rect_corners() -> PackedVector2Array:
	var out := PackedVector2Array()
	var a: Vector2 = _rect_from
	for c: Vector2 in [a, Vector2(_mouse.x, a.y), _mouse, Vector2(a.x, _mouse.y)]:
		var p: Variant = _cam.ground_point(c)
		if p == null:
			return PackedVector2Array()
		out.append(p)
	return out


func _preview_rect() -> void:
	_draw_points = _rect_corners()
	if _draw_points.size() == 4:
		_draw_points.append(_draw_points[0])
	_draw_line.visible = true
	_update_draw_line()


func _finish_rect() -> void:
	var corners := _rect_corners()
	_rect_from = null
	if corners.size() < 4 or GreeneryGenerator.area_m2(corners) < 4.0:
		_cancel_drawing()
		_hud.set_status("Rechteck zu klein")
		return
	_draw_shape = "polygon"
	_draw_points = corners
	_close_shape()


func _brush_at() -> void:
	var p: Variant = _cam.ground_point(_mouse)
	if p == null:
		return
	if _brush_last != null and (p as Vector2).distance_to(_brush_last) < BRUSH_STEP:
		return
	_brush_last = p
	var at: Vector2 = (
		p + Vector2.from_angle(_place_rng.randf() * TAU) * _place_rng.randf() * BRUSH_RADIUS
	)
	if not _mask.is_free(at, 0.5):
		return
	var obj := {
		"key": _keys[_place_rng.randi_range(0, _keys.size() - 1)],
		"x": at.x,
		"z": at.y,
		"rot": _place_rng.randf_range(0.0, 360.0),
		"scale": 1.0 + _place_rng.randf_range(-0.15, 0.15),
	}
	_brush_batch.append(obj)
	_draft_view.show_objects(_brush_batch)


func _finish_brush() -> void:
	_brushing = false
	if _brush_batch.is_empty():
		return
	_store.add_objects(_brush_batch)
	_draft_view.clear()
	_changed("Pinsel: %d Objekte" % _brush_batch.size())
	_brush_batch = []
