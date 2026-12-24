class_name MetroSection
extends Control
## Long section of the track being worked on: surface, tunnel and depth. A click flies there,
## dragging up or down changes the depth at that place.

## Fly to world point [param at].
signal chosen(at: Vector2)
## Change the depth by [param by] m at distance [param s].
signal sunk(s: float, by: float)
## The button was let go after changing the depth.
signal settled

const HEIGHT := 40.0
const EDGE := 6.0
## Numbers per place: distance, rail top, surface, x, z.
const ROW := 5
const STEP := 0.5

var _data := PackedFloat64Array()
var _hover := -1
var _grab := -1
var _grab_y := 0.0
var _moved := false
var _low := -12.0
var _high := 0.0


func _init() -> void:
	name = "Laengsschnitt"
	custom_minimum_size = Vector2(150.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(
		func() -> void:
			_hover = -1
			queue_redraw()
	)


## Shows `MetroNative.section`; empty hides the track.
func show_track(data: PackedFloat64Array) -> void:
	if data == _data:
		return
	_data = data
	if _grab < 0:
		_high = -INF
		_low = INF
		for i: int in count():
			_high = maxf(_high, data[i * ROW + 2])
			_low = minf(_low, data[i * ROW + 1])
		_low -= 3.0
		_high += 1.0
	queue_redraw()


## The pointer on the map stands above distance [param s] of the track; NAN: beside it.
func point_at(s: float) -> void:
	if _grab >= 0 or get_global_rect().has_point(get_global_mouse_position()):
		return
	var next := -1 if is_nan(s) or count() < 2 else _nearest(s)
	if next != _hover:
		_hover = next
		queue_redraw()


func count() -> int:
	return _data.size() / ROW


## "312 m · 6,0 bis 9,0 m tief · steilste Stelle 1,2 %" of `MetroNative.section`.
static func summary(data: PackedFloat64Array) -> String:
	var low := INF
	var deep := -INF
	var steep := 0.0
	for i: int in data.size() / ROW:
		var j := i * ROW
		low = minf(low, data[j + 2] - data[j + 1])
		deep = maxf(deep, data[j + 2] - data[j + 1])
		var run := data[j] - data[j - ROW] if i > 0 else 0.0
		if run > 0.5:
			steep = maxf(steep, absf(data[j + 1] - data[j + 1 - ROW]) / run)
	var parts: Array[String] = ["%d m" % roundi(data[data.size() - ROW])]
	if deep - low < 0.1:
		parts.append(MetroText.depth(0.0, deep))
	else:
		parts.append("%s bis %s" % [MetroText.number(low), MetroText.depth(0.0, deep)])
	if steep > MetroText.FLAT:
		parts.append("steilste Stelle %s %%" % MetroText.number(steep * 100.0))
	return " · ".join(parts)


func _gui_input(event: InputEvent) -> void:
	if count() < 2:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if mb.pressed:
			_grab = _index_at(mb.position.x)
			_grab_y = mb.position.y
			_moved = false
		else:
			_let_go()
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	accept_event()
	if _grab < 0:
		_hover = _index_at(mm.position.x)
		queue_redraw()
		return
	var steps := int((mm.position.y - _grab_y) / _pixels(STEP))
	if steps != 0:
		_grab_y += steps * _pixels(STEP)
		_moved = true
		sunk.emit(_data[_grab * ROW], -steps * STEP)


func _let_go() -> void:
	var i := _grab
	_grab = -1
	if _moved:
		settled.emit()
	elif i >= 0 and i < count():
		chosen.emit(Vector2(_data[i * ROW + 3], _data[i * ROW + 4]))


## Pixels for [param metres] of depth, at least three so that dragging stays calm.
func _pixels(metres: float) -> float:
	return maxf(3.0, metres / maxf(1.0, _high - _low) * (size.y - 2.0 * EDGE))


func _index_at(x: float) -> int:
	return _nearest((x - EDGE) / maxf(1.0, size.x - 2.0 * EDGE) * _far())


func _nearest(s: float) -> int:
	var best := 0
	for i: int in count():
		if absf(_data[i * ROW] - s) < absf(_data[best * ROW] - s):
			best = i
	return best


func _far() -> float:
	return maxf(1.0, _data[(count() - 1) * ROW])


func _spot(s: float, y: float) -> Vector2:
	return Vector2(
		EDGE + s / _far() * (size.x - 2.0 * EDGE),
		EDGE + (_high - y) / maxf(1.0, _high - _low) * (size.y - 2.0 * EDGE)
	)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(NeonPalette.NIGHT_SKY, 0.6))
	var font := get_theme_default_font()
	if count() < 2:
		var text := "Längsschnitt: auf eine Strecke zeigen"
		var at := Vector2(EDGE, size.y * 0.5 + 2.0)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, NeonPalette.UI_TEXT_DIM)
		return
	var street := PackedVector2Array()
	var rail := PackedVector2Array()
	for i: int in count():
		street.append(_spot(_data[i * ROW], _data[i * ROW + 2]))
		rail.append(_spot(_data[i * ROW], _data[i * ROW + 1]))
	draw_polyline(street, NeonPalette.SIDEWALK_JOINT, 1.0)
	draw_polyline(rail, NeonPalette.NEON_CYAN, 2.0, true)
	var mark := _grab if _grab >= 0 else _hover
	if mark < 0 or mark >= count():
		var figures := summary(_data)
		var under := Vector2(EDGE, size.y - 3.0)
		draw_string(font, under, figures, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, NeonPalette.UI_TEXT_DIM)
		return
	draw_line(street[mark], rail[mark], Color(NeonPalette.MOON, 0.6), 1.0)
	draw_circle(rail[mark], 2.5, NeonPalette.NEON_YELLOW)
	var text := MetroText.depth(_data[mark * ROW + 1], _data[mark * ROW + 2])
	var x := clampf(rail[mark].x + 4.0, EDGE, size.x - 40.0)
	draw_string(
		font, Vector2(x, size.y - 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, NeonPalette.MOON
	)
