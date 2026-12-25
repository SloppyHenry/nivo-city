class_name MinimapGround
extends Node2D
## The city on the [Minimap]: one picture around an anchor point ([CityMapSurface]), then only
## turned and moved with the player, with subway and route in it. Drawn anew after
## [constant SLACK] of the radius or a zoom.

## Drawn beyond the visible part, as a share of the radius.
const SLACK := 0.35
## Below this many pixels per metre places stay off: the minimap would be full of them.
const PINS_FROM := 0.3

## The badges around the anchor ([MinimapPin]); the minimap puts them above the picture.
var pins := Node2D.new()
var _surface := CityMapSurface.new()
var _data: CityMapData = null
var _anchor := Vector2.INF
var _scale := 0.0
var _px := 0.0
var _side := 0.0
var _route := PackedVector2Array()


func _init() -> void:
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_surface)
	pins.show_behind_parent = true


func use(data: CityMapData) -> void:
	_data = data
	_surface.use(data, true)
	renew()


## Forces a new picture (other places).
func renew() -> void:
	_anchor = Vector2.INF


## Shows the city for world point [param view] at [param mid], [param heading] up, [param scale]
## pixels per metre, [param radius] pixels around; the window has [param px] pixels per pixel.
func show_view(
	view: Vector2, mid: Vector2, heading: float, scale: float, radius: float, px: float
) -> void:
	var fresh := _anchor == Vector2.INF or scale != _scale or px != _px
	if fresh or view.distance_to(_anchor) * scale > radius * SLACK:
		_anchor = view
		_scale = scale
		_px = px
		_side = radius * 2.0 * (1.0 + SLACK) + 2.0
		var pixels := ceili(_side * px)
		_surface.show_view(view, scale * px, Vector2i(pixels, pixels), px * 0.5)
		_gather()
		queue_redraw()
	transform = placement(_anchor, view, mid, heading, scale)


## Frame in which a world point p is drawn at (p − [param anchor]) · [param scale]; the same
## place as [method Minimap.to_map].
static func placement(
	anchor: Vector2, view: Vector2, mid: Vector2, heading: float, scale: float
) -> Transform2D:
	var x := Minimap.to_map(Vector2.RIGHT, Vector2.ZERO, heading, 1.0)
	var y := Minimap.to_map(Vector2.DOWN, Vector2.ZERO, heading, 1.0)
	return Transform2D(x, y, mid + Minimap.to_map(anchor, view, heading, scale))


## The route, drawn into the picture's frame.
func show_route(line: PackedVector2Array) -> void:
	_route = line
	queue_redraw()


## Moves the badges to their places in [param frame] (world to pixels) inside [param area].
func place_pins(frame: Transform2D, area: Rect2) -> void:
	for pin: MinimapPin in pins.get_children():
		pin.position = frame * pin.at
		pin.visible = area.has_point(pin.position)


func _gather() -> void:
	for old: Node in pins.get_children():
		pins.remove_child(old)
		old.free()
	if _data == null or _scale * 2.0 < PINS_FROM:
		return
	var frame := Transform2D(0.0, Vector2(_scale, _scale), 0.0, -_anchor * _scale)
	var half := Vector2(_side, _side) * 0.5
	var joined := MapPins.groups(_data.places, _scale, true)
	for pin: Dictionary in MapPins.layout(joined, frame, Rect2(-half, half * 2.0), []):
		pins.add_child(MinimapPin.new(pin))


func _draw() -> void:
	if _data == null or _anchor == Vector2.INF:
		return
	var half := Vector2(_side, _side) * 0.5
	draw_texture_rect(_surface.get_texture(), Rect2(-half, half * 2.0), false)
	var frame := Transform2D(0.0, Vector2(_scale, _scale), 0.0, -_anchor * _scale)
	for m: Dictionary in _data.metro:
		draw_polyline(frame * (m["line"] as PackedVector2Array), m["color"], 1.3, true)
	MapMarks.route(self, frame * _route)
