class_name CityMapBoard
extends Control
## The picture of a big city map, north up: the ground of [CityMapSurface], the route, names,
## places, goal, home, car and player, compass and scale. [NaviMap] moves it and handles input.

## World units per scale bar.
const STEPS: Array[float] = [50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0]
const EDGE := 10.0

var minimap: Minimap
## Where the own car stands and the goal of the taxi map ([constant Vector2.INF] = none).
var car := Vector2.INF
var pick := Vector2.INF
## Rects of the panels above the map: names and places stay out of them.
var blocked: Array[Rect2] = []
## Pixel under the pointer, [constant Vector2.INF] outside.
var pointer := Vector2.INF
## The pin under the pointer ([method MapPins.groups]); {} without one.
var hovered: Dictionary = {}
var _surface := CityMapSurface.new()
var _data: CityMapData = null
var _labels := CityMapLabels.new()
var _pins: Array[Dictionary] = []
var _groups: Array[Dictionary] = []
var _groups_key: Array = []
var _view := Vector2.ZERO
var _scale := 1.0


func _init(source: Minimap) -> void:
	name = "Kartenflaeche"
	minimap = source
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(_surface)


## Shows the world around [param view] with [param metres] to the shorter edge.
func show_view(view: Vector2, metres: float) -> void:
	if _data != minimap.city:
		_data = minimap.city
		_surface.use(_data)
	_view = view
	_scale = minf(size.x, size.y) * 0.5 / metres
	var px := CityMapSurface.pixels(self)
	_surface.show_view(view, _scale * px, Vector2i((size * px).round()), px * 0.5)
	queue_redraw()


## Finds the place under the pointer again; true if it is another one.
func hover(at: Vector2) -> bool:
	pointer = at
	var pin := MapPins.at(_pins, at) if at != Vector2.INF else {}
	if is_same(pin, hovered) or pin.is_empty() and hovered.is_empty():
		return false
	hovered = pin
	queue_redraw()
	return true


func to_px() -> Transform2D:
	return Transform2D(0.0, Vector2(_scale, _scale), 0.0, size * 0.5 - _view * _scale)


func _draw() -> void:
	draw_texture_rect(_surface.get_texture(), Rect2(Vector2.ZERO, size), false)
	if _data == null:
		return
	var frame := to_px()
	var area := Rect2(Vector2.ZERO, size)
	var close := _scale * 2.0 >= MapPins.BADGE_FROM
	for m: Dictionary in _data.metro:
		var line: PackedVector2Array = frame * (m["line"] as PackedVector2Array)
		draw_polyline(line, Color(MapPalette.HALO, 0.9), 2.6 if close else 2.0, true)
		draw_polyline(line, m["color"], 1.5 if close else 1.1, true)
	MapMarks.route(self, frame * minimap.route)
	_pins = MapPins.layout(_joined(close), frame, area, blocked)
	MapPins.draw(self, _pins, close)
	_labels.draw(self, _data, frame, area, blocked, MapPins.boxes(_pins, close))
	_draw_marks(frame)
	_draw_scale()
	_draw_hovered(frame)
	if PadMode.active():
		_draw_cross()


## The joined places, found again only after a zoom or a click in the legend.
func _joined(close: bool) -> Array[Dictionary]:
	var key := [_data, _scale, close, _data.places.size(), MapPins.hidden.duplicate()]
	if key != _groups_key:
		_groups_key = key
		_groups = MapPins.groups(_data.places, _scale, close)
	return _groups


func _draw_marks(frame: Transform2D) -> void:
	if minimap.home != Vector2.INF:
		HomeMarker.draw(self, frame * minimap.home)
	if car != Vector2.INF:
		MapMarks.badge(self, frame * car, 5.6, &"car", NeonPalette.NEON_YELLOW)
	if minimap.errand != Vector2.INF:
		draw_circle(frame * minimap.errand, 4.0, Minimap.ERRAND_COLOR, true, -1.0, true)
	var ahead := Minimap.to_map(
		Vector2(sin(minimap.yaw), cos(minimap.yaw)), Vector2.ZERO, NaviMap.NORTH, 1.0
	)
	MapMarks.player(self, frame * minimap.center, ahead.angle() + PI * 0.5)
	if minimap.goal != Vector2.INF:
		MapMarks.goal(self, frame * minimap.goal)
	if pick != Vector2.INF:
		MapMarks.goal(self, frame * pick, TaxiLook.COLOR)


## Compass and a scale bar of a round length, bottom left.
func _draw_scale() -> void:
	var low := size.y - EDGE - 8.0
	var at := Vector2(EDGE + 8.5, low)
	draw_circle(at, 8.5, Color(MapPalette.PANEL, 0.93), true, -1.0, true)
	draw_arc(at, 8.5, 0.0, TAU, 28, NeonMenuColors.violet, 0.8, true)
	draw_colored_polygon(
		PackedVector2Array(
			[at + Vector2(0, -6.5), at + Vector2(2.4, -1.5), at + Vector2(-2.4, -1.5)]
		),
		MapPalette.SQUARE_NAME
	)
	MapMarks.text(self, "N", at + Vector2(-2.0, 5.0), 6, MapPalette.TEXT)
	var metres := STEPS[0]
	for s: float in STEPS:
		if s * _scale <= 90.0:
			metres = s
	var left := at + Vector2(17.0, 4.5)
	var right := left + Vector2(metres * _scale, 0.0)
	var up := Vector2(0.0, -2.5)
	draw_polyline(
		PackedVector2Array([left + up, left, right, right + up]), MapPalette.TEXT, 1.0, true
	)
	var words := MapWords.distance(metres) if metres < 1000.0 else "%d km" % (metres / 1000.0)
	var mid := (left.x + right.x - MapMarks.width(words, 6)) * 0.5
	MapMarks.text(self, words, Vector2(mid, left.y - 3.5), 6, MapPalette.TEXT)


## Name, kind and distance of the place under the pointer.
func _draw_hovered(frame: Transform2D) -> void:
	if hovered.is_empty():
		return
	var kind := str(hovered["kind"])
	var words := MapPins.group_title(hovered)
	var way := MapWords.distance(minimap.center.distance_to(hovered["at"]))
	var below := "%s · %s %s" % [MapWords.of(kind), way, MapWords.of("entfernt")]
	if int(hovered["count"]) > 1:
		below = MapWords.of("naeher")
	var wide := maxf(MapMarks.width(words, 8), MapMarks.width(below, 6)) + 12.0
	var at: Vector2 = frame * (hovered["at"] as Vector2) + Vector2(9.0, -28.0)
	at = at.clamp(Vector2(4, 4), size - Vector2(wide + 4.0, 28.0))
	draw_style_box(panel(MapPins.KINDS[StringName(kind)][1]), Rect2(at, Vector2(wide, 24.0)))
	MapMarks.text(self, words, at + Vector2(6, 10), 8, MapPalette.TEXT)
	MapMarks.text(self, below, at + Vector2(6, 19.5), 6, MapPalette.TEXT_DIM)


## With a gamepad the goal goes to the middle.
func _draw_cross() -> void:
	var mid := size * 0.5
	for turn: int in 4:
		var out := Vector2.RIGHT.rotated(turn * PI * 0.5)
		draw_line(mid + out * 3.0, mid + out * 9.0, MapPalette.HALO, 2.4, true)
		draw_line(mid + out * 3.5, mid + out * 8.5, MapPalette.TEXT, 1.2, true)


## Dark box of everything that floats above a city map.
static func panel(edge: Color = NeonMenuColors.violet) -> StyleBoxFlat:
	return NeonMenuStyle.box(
		Color(MapPalette.PANEL, 0.93), Color(edge, 0.8), NeonMenuStyle.RADIUS, 0.0, 6.0, 4.0
	)
