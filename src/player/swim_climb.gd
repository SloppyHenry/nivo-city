class_name SwimClimb
extends RefCounted
## The figure pulls itself out of the water ([AvatarSwim]): first up, then a step onto the edge.

## It takes this long (s).
const TIME := 0.9
## Share of the time for the way up.
const UP := 0.6

var to := Vector3.ZERO
var _from := Vector3.ZERO
var _t := -1.0


func start(p_from: Vector3, p_to: Vector3) -> void:
	_from = p_from
	to = p_to
	_t = 0.0


func active() -> bool:
	return _t >= 0.0


## Place after [param delta]; not active any more once it stands on the edge.
func step(delta: float) -> Vector3:
	_t += delta / TIME
	var t := minf(_t, 1.0)
	if _t >= 1.0:
		_t = -1.0
	var up := Vector3(_from.x, to.y, _from.z)
	return _from.lerp(up, t / UP) if t <= UP else up.lerp(to, (t - UP) / (1.0 - UP))
