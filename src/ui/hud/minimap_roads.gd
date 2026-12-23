class_name MinimapRoads
extends Node2D
## The streets on the [Minimap]: drawn once around an anchor point, then only turned and moved
## with the player. Redrawn after [constant SLACK] of the drawn radius or a zoom.

## Drawn beyond the visible part, as a share of the reach.
const SLACK := 0.12

var _map: Minimap
var _anchor := Vector2.INF
var _scale := 0.0
var _reach := 0.0


func _init(map: Minimap) -> void:
	_map = map
	show_behind_parent = true


## Forces a new drawing (other streets).
func renew() -> void:
	_anchor = Vector2.INF


## Shows the streets for world point [param view] at [param mid], [param heading] up,
## [param scale] pixels per metre, [param reach] m far.
func show_view(view: Vector2, mid: Vector2, heading: float, scale: float, reach: float) -> void:
	if scale != _scale or _anchor.x == INF or view.distance_to(_anchor) > reach * SLACK:
		_anchor = view
		_scale = scale
		_reach = reach * (1.0 + SLACK)
		queue_redraw()
	transform = placement(_anchor, view, mid, heading, scale)


## Frame in which a street point p is drawn at (p − [param anchor]) · [param scale]; the same
## place as [method Minimap.to_map].
static func placement(
	anchor: Vector2, view: Vector2, mid: Vector2, heading: float, scale: float
) -> Transform2D:
	var x := Minimap.to_map(Vector2.RIGHT, Vector2.ZERO, heading, 1.0)
	var y := Minimap.to_map(Vector2.DOWN, Vector2.ZERO, heading, 1.0)
	return Transform2D(x, y, mid + Minimap.to_map(anchor, view, heading, scale))


func _draw() -> void:
	if _anchor.x == INF:
		return
	var half := Vector2(_reach, _reach)
	var seen := Rect2(_anchor - half, half * 2.0)
	var flat := Transform2D(0.0, Vector2(_scale, _scale), 0.0, -_anchor * _scale)
	for i: int in _map.roads.size():
		if seen.intersects(_map.road_box[i], true):
			_map.draw_road(self, i, flat * _map.roads[i])
