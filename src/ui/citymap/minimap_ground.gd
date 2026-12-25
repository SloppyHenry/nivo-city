class_name MinimapGround
extends Node2D
## The city on the [Minimap]: one picture around an anchor point ([CityMapSurface]), then only
## turned and moved with the player. Drawn anew after [constant SLACK] of the radius or a zoom.

## Drawn beyond the visible part, as a share of the radius.
const SLACK := 0.35
## Below this many pixels per metre places stay off: the minimap would be full of them.
const PINS_FROM := 0.3

var _surface := CityMapSurface.new()
var _data: CityMapData = null
var _anchor := Vector2.INF
var _scale := 0.0
var _px := 0.0
var _side := 0.0
## Places around the anchor: {place, count, px}.
var _pins: Array[Dictionary] = []


func _init() -> void:
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_surface)


func use(data: CityMapData) -> void:
	_data = data
	_surface.use(data)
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


## The subway lines in [param frame] (world to pixels).
func draw_metro(item: CanvasItem, frame: Transform2D) -> void:
	for m: Dictionary in _data.metro if _data != null else []:
		item.draw_polyline(frame * (m["line"] as PackedVector2Array), m["color"], 1.3, true)


## The places inside [param area], upright whatever the heading.
func draw_pins(item: CanvasItem, frame: Transform2D, area: Rect2) -> void:
	var seen: Array[Dictionary] = []
	for p: Dictionary in _pins:
		var px := frame * (p["place"]["at"] as Vector2)
		if area.has_point(px):
			p["px"] = px
			seen.append(p)
	MapPins.draw(item, seen, true, Minimap.PIN_RADIUS)


func _gather() -> void:
	_pins.clear()
	if _data == null or _scale * 2.0 < PINS_FROM:
		return
	var frame := Transform2D(0.0, Vector2(_scale, _scale), 0.0, -_anchor * _scale)
	var half := Vector2(_side, _side) * 0.5
	_pins = MapPins.layout(_data.places, frame, Rect2(-half, half * 2.0), [], true)


func _draw() -> void:
	if _data == null:
		return
	var half := Vector2(_side, _side) * 0.5
	draw_texture_rect(_surface.get_texture(), Rect2(-half, half * 2.0), false)
