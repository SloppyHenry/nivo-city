class_name NaviMap
extends PanelContainer
## Key M: the big navigation map in the game, north up. A click sets the goal, A drives to the
## parked car, B tows it to a kerb spot near home ([OwnCarDesk]), H home ([HomeMarker]), L to
## the nearest charging station, Delete clears the route, the wheel zooms, dragging moves the
## map, Z centres on you. The same route as NivOS Navi: the server computes it and sends it to
## the game and every app ([MobilDesk]). Display and requests only.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)

const KEY := KEY_M
const TITLE := "NAVI  [M]"
const HELP := (
	"Klick: Ziel · A: Auto · B: Auto herholen · H: Zuhause\n"
	+ "L: Ladesäule · Entf: löschen · Z: zu mir · Rad: Zoom"
)
const PAD_HELP := "A: zum Auto · LB: Auto herholen · Y: Ladesäule\nX: löschen · RB: zu mir · B: schließen"
const FONT_SIZE := 8
## North up: forward is -z.
const NORTH := PI
const MIN_RANGE_M := 120.0
const MAX_RANGE_M := 4000.0
## Dragging less than this (px) counts as a click.
const CLICK_PX := 6.0
## Side of the square map in px, at most this share of the shorter screen side.
## In pixels of the 640×360 base viewport (the window shows it scaled).
const SIDE_PX := 260.0
const SIDE_SHARE := 0.8

var minimap: Minimap
## World point in the middle of the map and metres from there to the shorter edge.
var view := Vector2.ZERO
var range_m := 600.0
var stations: Array = []
var _car: Dictionary = {}
var _note := ""
var _canvas := Control.new()
var _text: Array[String] = []
var _pressed_at := Vector2.INF
var _dragged := false
var _followed := true
var _drawn: Array = []
var _hint_bar: HintBar = null


func _init(source: Minimap) -> void:
	name = "NaviMap"
	minimap = source
	theme = UiTheme.build()
	visible = false
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_preset(Control.PRESET_CENTER)
	_fit(Vector2(SIDE_PX, SIDE_PX))
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	add_child(_canvas)
	_hint_bar = HintBar.new(5, 5)
	_hint_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_bar.offset_bottom = -3.0
	_hint_bar.offset_top = -15.0
	_hint_bar.set_hints(
		[["Klick", "Ziel"], ["A", "Auto"], ["H", "Zuhause"], ["L", "Laden"], ["Entf", "Weg"]],
		[["A", "Auto"], ["Y", "Laden"], ["X", "Weg"], ["RB", "Zu mir"], ["B", "Zu"]]
	)
	add_child(_hint_bar)
	_restyle()
	_update_text()


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_restyle()


func _restyle() -> void:
	var style: int = Settings.data.display.hud_style
	if style == SettingsOptions.HudStyle.SCHLICHT:
		style = SettingsOptions.HudStyle.GEDAEMPFT
	var look := HudLook.of(style)
	var box := HudParts.glass_box(look, look.profile, 8, Vector2.ZERO)
	box.bg_color = Color(NeonPalette.SIGN_PANEL, 0.94)
	box.shadow_size = 0
	add_theme_stylebox_override("panel", box)
	HudSheen.attach(self, look.profile, 8, look.glow > 0)


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		_restyle()


## Takes the parked car from [param state] and redraws the route.
func show_state(state: ClientState) -> void:
	var car := state.car()
	_car = car if bool(car.get("abgestellt", false)) else {}
	_note = ""
	_update_text()
	_canvas.queue_redraw()


## A refusal of the server ("Dorthin führt keine Straße").
func show_refusal(_code: String, text: String) -> void:
	_note = text
	_update_text()


## Square of [constant SIDE_PX], smaller on small screens, centred.
func _fit(screen: Vector2) -> void:
	var side := minf(SIDE_PX, minf(screen.x, screen.y) * SIDE_SHARE)
	offset_left = -side * 0.5
	offset_right = side * 0.5
	offset_top = -side * 0.5
	offset_bottom = side * 0.5


func _process(_delta: float) -> void:
	if not visible:
		return
	if _followed:
		view = minimap.center
	# Redraw only when something on the map changed, not every frame.
	var key := [view.snapped(Vector2.ONE), range_m, minimap.center.snapped(Vector2.ONE * 2.0)]
	key.append_array([snappedf(minimap.yaw, 0.1), minimap.route.size(), minimap.goal, size])
	if key != _drawn:
		_drawn = key
		_canvas.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY) or visible and HudCard.pressed(event, KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		visible = not visible and HudCard.pressed(event, KEY)
		_followed = true
		return
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_A:
			if not _car.is_empty():
				_go(Vector2(float(_car["x"]), float(_car["z"])), "Mein Auto")
		KEY_B:
			requested.emit(
				func(id: int, player: String) -> Dictionary:
					return MobilMessage.simple(MobilMessage.AUTO_HOLEN, id, player)
			)
		KEY_H:
			if minimap.home != Vector2.INF:
				_go(minimap.home, HomeMarker.LABEL)
		KEY_L:
			var s := nearest_station(stations, minimap.center)
			if not s.is_empty():
				_go(Vector2(float(s["x"]), float(s["z"])), str(s.get("name", "Ladesäule")))
		KEY_DELETE, KEY_BACKSPACE:
			requested.emit(
				func(id: int, player: String) -> Dictionary:
					return MobilMessage.clear_goal(id, player)
			)
		KEY_Z:
			_followed = true
		_:
			return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		range_m = clampf(range_m / mag.factor, MIN_RANGE_M, MAX_RANGE_M)
		accept_event()
		return
	var pg := event as InputEventPanGesture
	if pg != null and absf(pg.delta.y) > 0.01:
		range_m = clampf(range_m * pow(1.15, pg.delta.y * 0.5), MIN_RANGE_M, MAX_RANGE_M)
		accept_event()
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				range_m = clampf(range_m / 1.2, MIN_RANGE_M, MAX_RANGE_M)
			MOUSE_BUTTON_WHEEL_DOWN:
				range_m = clampf(range_m * 1.2, MIN_RANGE_M, MAX_RANGE_M)
			MOUSE_BUTTON_LEFT:
				_pressed_at = button.position
				_dragged = false
		accept_event()
	elif button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if not _dragged and _pressed_at != Vector2.INF:
			_go(world_at(button.position), "Kartenpunkt")
		_pressed_at = Vector2.INF
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null and _pressed_at != Vector2.INF:
		if motion.position.distance_to(_pressed_at) > CLICK_PX:
			_dragged = true
		if _dragged:
			view -= Minimap.from_map(motion.relative, Vector2.ZERO, NORTH, _scale())
			_followed = false
		accept_event()


## World xz under the map pixel [param px].
func world_at(px: Vector2) -> Vector2:
	return point_at(px, size, view, range_m)


## World xz under pixel [param px] of a map of [param area] pixels showing [param middle]
## with [param metres] to the shorter edge, north up.
static func point_at(px: Vector2, area: Vector2, middle: Vector2, metres: float) -> Vector2:
	var scale := minf(area.x, area.y) * 0.5 / metres
	return Minimap.from_map(px - area * 0.5, middle, NORTH, scale)


## The station of [param list] ({x, z, name}) nearest to [param at]; {} without one.
static func nearest_station(list: Array, at: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var dist := INF
	for s: Variant in list:
		if s is Dictionary and s.has("x") and s.has("z"):
			var d := at.distance_to(Vector2(float(s["x"]), float(s["z"])))
			if d < dist:
				dist = d
				best = s
	return best


func _go(at: Vector2, label: String) -> void:
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.goal(id, player, at.x, at.y, label)
	)


func _scale() -> float:
	return minf(size.x, size.y) * 0.5 / range_m


func _paint() -> void:
	var mid := size * 0.5
	var scale := _scale()
	for s: Variant in stations:
		if s is Dictionary:
			var at := Vector2(float(s["x"]), float(s["z"]))
			var px := mid + Minimap.to_map(at, view, NORTH, scale)
			_canvas.draw_rect(Rect2(px - Vector2(3, 3), Vector2(6, 6)), NeonPalette.NEON_GREEN)
	if not _car.is_empty():
		var car := Vector2(float(_car["x"]), float(_car["z"]))
		_canvas.draw_circle(
			mid + Minimap.to_map(car, view, NORTH, scale), 5.0, NeonPalette.NEON_YELLOW
		)
	minimap.draw_map(_canvas, mid, scale, view, NORTH, minf(size.x, size.y) * 0.5 - 8.0)
	# Title and route above the bottom amber KeyCap HintBar.
	var line_h := FONT_SIZE + 3.0
	var foot_h := 18.0
	var top := size.y - foot_h - line_h * _text.size() - 4.0
	_canvas.draw_rect(Rect2(0, top, size.x, size.y - top), Color(NeonPalette.SIGN_PANEL, 0.88))
	for i: int in _text.size():
		var color := NeonPalette.NEON_CYAN if i == 0 else NeonPalette.UI_TEXT
		Minimap.text_at(_canvas, _text[i], Vector2(0, top + line_h * (i + 1)), size.x, color)


func _update_text() -> void:
	var lines := [TITLE, HudInfo.navi_text(minimap.navi())]
	if not _note.is_empty():
		lines.append(_note)
	_text.clear()
	for l: String in lines:
		if not l.is_empty():
			_text.append_array(l.split("\n"))
	_drawn = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		_update_text()
		_fit(get_viewport_rect().size)
		_drawn = []
	if what == NOTIFICATION_RESIZED:
		_canvas.size = size
