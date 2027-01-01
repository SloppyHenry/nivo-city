class_name InteriorSolid
extends StaticBody3D
## Walls and floors of one floor of an [InteriorRoom]. A big house comes in several shapes
## ([method InteriorCollision.shapes]): attaching them all in one frame would stop the picture.
## While the figure is still on its way to the door they go in one per frame.

var _rest: Array[Shape3D] = []


## Takes the [param shapes]; [param slowly]: the first now, the others one per frame.
func take(shapes: Array, slowly: bool) -> void:
	_rest.assign(shapes)
	_next()
	while not slowly and not _rest.is_empty():
		_next()
	set_process(not _rest.is_empty())


func _process(_delta: float) -> void:
	_next()
	set_process(not _rest.is_empty())


func _next() -> void:
	if _rest.is_empty():
		return
	var node := CollisionShape3D.new()
	node.shape = _rest.pop_front()
	add_child(node)
