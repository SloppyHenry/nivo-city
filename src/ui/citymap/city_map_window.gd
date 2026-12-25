class_name CityMapWindow
extends PanelContainer
## A city map over the whole screen: moving, zooming, the panels above it and the way from a
## click to a goal. [NaviMap] adds the keys and requests of the navigation, [TaxiMap] those of
## the taxi.

## North up: forward is -z.
const NORTH := PI
const MIN_RANGE_M := 90.0
const MAX_RANGE_M := 6000.0
## Range around the player after Z.
const NEAR_M := 260.0
## Dragging less than this (px) counts as a click.
const CLICK_PX := 6.0
## Panels keep this far from the screen edge (px of the 640 × 360 interface).
const EDGE := 10.0
## Height of the strip with compass, scale and key prompts.
const LOW_BAR := 30.0
## Smoothness of the zoom (1/s) and speed of keys and sticks (screens per second).
const ZOOM_SPEED := 14.0
const PAN_SPEED := 0.9
const STICK_DEAD := 0.2

var minimap: Minimap
## World point in the middle of the map and metres from there to the shorter edge.
var view := Vector2.ZERO
var range_m := 600.0
var _board: CityMapBoard
var _legend := MapLegend.new()
var _card := MapGoalCard.new()
var _hints := HintBar.new(6, 6)
var _hint_box := PanelContainer.new()
## The range the zoom runs to, and the pixel that stays where it is meanwhile.
var _aim := 600.0
var _anchor := Vector2.INF
var _pressed_at := Vector2.INF
var _dragged := false
var _followed := false
var _drawn: Array = []


func _init(source: Minimap) -> void:
	minimap = source
	theme = UiTheme.build()
	visible = false
	z_index = 30
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_board = CityMapBoard.new(source)
	add_child(_board)
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(over)
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_theme_stylebox_override("panel", CityMapBoard.panel())
	_hint_box.add_child(_hints)
	for part: Control in [_legend, _card, _hint_box]:
		over.add_child(part)
	_legend.changed.connect(
		func() -> void:
			_drawn = []
			minimap.renew_places()
	)
	mouse_exited.connect(func() -> void: _board.hover(Vector2.INF))
	_set_hints()


## Shows the whole city in the part of the screen that no panel covers.
func fit_city() -> void:
	var box := Rect2(minimap.center, Vector2.ZERO).grow(NEAR_M)
	if minimap.city != null and minimap.city.bounds.has_area():
		box = minimap.city.bounds.grow(20.0)
	_place_panels()
	var free := free_area()
	var scale := minf(free.size.x / box.size.x, free.size.y / box.size.y)
	range_m = clampf(minf(size.x, size.y) * 0.5 / scale, MIN_RANGE_M, MAX_RANGE_M)
	view = box.get_center() - (free.get_center() - size * 0.5) / scale
	_followed = false
	settle()


## Right of the legend and the goal, above compass and key prompts.
func free_area() -> Rect2:
	var at := Vector2(EDGE * 2.0 + MapLegend.WIDTH, EDGE)
	return Rect2(at, (size - at - Vector2(EDGE, LOW_BAR + EDGE)).max(Vector2(80, 80)))


## Ends a running zoom where the map is now.
func settle() -> void:
	_aim = range_m
	_anchor = Vector2.INF


func _process(delta: float) -> void:
	if not visible:
		return
	_steer(delta)
	_zoom_on(delta)
	if _followed:
		view = minimap.center
	_place_panels()
	# Redraw only when something on the map changed, not every frame.
	var key := [view, range_m, minimap.center.snapped(Vector2.ONE), minimap.goal, minimap.errand]
	key.append_array([snappedf(minimap.yaw, 0.1), minimap.route.size(), size, PadMode.active()])
	key.append_array([_board.car, _board.pick, minimap.city, CityMapSurface.pixels(self)])
	if key != _drawn:
		_drawn = key
		_board.show_view(view, range_m)


## Arrow keys and the left stick move the map, the triggers zoom.
func _steer(delta: float) -> void:
	var move := Vector2.ZERO
	if not PadMode.active():
		move.x = _held(KEY_RIGHT) - _held(KEY_LEFT)
		move.y = _held(KEY_DOWN) - _held(KEY_UP)
	else:
		for pad: int in Input.get_connected_joypads():
			var stick := Vector2(
				Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)
			)
			if stick.length() > STICK_DEAD:
				move = stick
			var pull := (
				Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT)
				- Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
			)
			if absf(pull) > STICK_DEAD:
				_zoom(pow(3.0, -pull * delta), size * 0.5)
		_board.hover(size * 0.5)
	if move != Vector2.ZERO:
		view += move.limit_length() * range_m * 2.0 * PAN_SPEED * delta
		_followed = false


static func _held(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0


func _zoom(factor: float, at: Vector2) -> void:
	_aim = clampf(_aim * factor, MIN_RANGE_M, MAX_RANGE_M)
	_anchor = at


func _zoom_on(delta: float) -> void:
	if is_equal_approx(range_m, _aim):
		return
	var fixed := world_at(_anchor) if _anchor != Vector2.INF else view
	range_m = lerpf(range_m, _aim, 1.0 - exp(-ZOOM_SPEED * delta))
	if absf(range_m - _aim) < _aim * 0.002:
		range_m = _aim
	if _anchor != Vector2.INF and not _followed:
		view += fixed - world_at(_anchor)


func _place_panels() -> void:
	_legend.position = Vector2(EDGE, EDGE)
	_card.position = Vector2(EDGE, _legend.get_rect().end.y + 5.0)
	_hint_box.size = _hint_box.get_combined_minimum_size()
	_hint_box.position = size - _hint_box.size - Vector2(EDGE, EDGE)
	var low := Rect2(0.0, size.y - 32.0, 130.0, 32.0)
	_board.blocked = [
		_legend.get_rect().grow(3), _card.get_rect().grow(3), _hint_box.get_rect().grow(3), low
	]


## Keys that change what the map shows; the same on the taxi map.
func _view_key(code: Key) -> bool:
	match code:
		KEY_Z:
			_followed = true
			_aim = minf(_aim, NEAR_M)
			_anchor = Vector2.INF
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			_zoom(1.0 / 1.4, size * 0.5)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom(1.4, size * 0.5)
		KEY_PAGEUP:
			_legend.choose(-1)
		KEY_PAGEDOWN:
			_legend.choose(1)
		KEY_SPACE:
			_legend.toggle_chosen()
		_:
			return code >= KEY_1 and code <= KEY_9 and _legend.toggle(code - KEY_1)
	return true


func _gui_input(event: InputEvent) -> void:
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		_zoom(1.0 / mag.factor, mag.position)
		accept_event()
		return
	var pg := event as InputEventPanGesture
	if pg != null and absf(pg.delta.y) > 0.01:
		_zoom(pow(1.15, pg.delta.y * 0.5), pg.position)
		accept_event()
		return
	var button := event as InputEventMouseButton
	if button != null:
		_press(button)
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null:
		_move(motion)
		accept_event()


func _press(button: InputEventMouseButton) -> void:
	if not button.pressed:
		if button.button_index == MOUSE_BUTTON_LEFT:
			if not _dragged and _pressed_at != Vector2.INF:
				_choose(button.position)
			_pressed_at = Vector2.INF
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.0 / 1.25, button.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.25, button.position)
		MOUSE_BUTTON_LEFT:
			_pressed_at = button.position
			_dragged = false


func _move(motion: InputEventMouseMotion) -> void:
	if _pressed_at == Vector2.INF:
		_board.hover(motion.position)
		return
	if motion.position.distance_to(_pressed_at) > CLICK_PX:
		_dragged = true
	if _dragged:
		view -= motion.relative * range_m * 2.0 / minf(size.x, size.y)
		_followed = false


## A goal at pixel [param px]: the place there, or the plain point.
func _choose(px: Vector2) -> void:
	_board.hover(px)
	var pin := _board.hovered
	if pin.is_empty():
		_go(world_at(px), MapWords.of("kartenpunkt"))
	elif int(pin["count"]) > 1 and _aim > MIN_RANGE_M:
		# Several places in one pin: closer, until they come apart.
		_zoom(0.4, px)
	else:
		_go(pin["place"]["at"], MapPins.title(pin["place"]))


## World xz under the map pixel [param px].
func world_at(px: Vector2) -> Vector2:
	return point_at(px, size, view, range_m)


## World xz under pixel [param px] of a map of [param area] pixels showing [param middle]
## with [param metres] to the shorter edge, north up.
static func point_at(px: Vector2, area: Vector2, middle: Vector2, metres: float) -> Vector2:
	var scale := minf(area.x, area.y) * 0.5 / metres
	return Minimap.from_map(px - area * 0.5, middle, NORTH, scale)


## Heading of the legend.
func _title() -> String:
	return MapWords.of("karte")


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		_legend.fill(minimap.city, _title())
		_update_text()
		fit_city()


## Asks for a goal at [param _at]; the maps decide what that means.
func _go(_at: Vector2, _label: String) -> void:
	pass


## Key prompts below the map.
func _set_hints() -> void:
	pass


## Fills the card on the top right.
func _update_text() -> void:
	pass
