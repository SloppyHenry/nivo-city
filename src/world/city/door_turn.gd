class_name DoorTurn
extends RefCounted
## Turning state of one revolving door: turns while someone is within the trigger
## radius, keeps turning for the run-on time and then stops on the next snap angle.

var angle := 0.0
## Settings the door was made with (`speed`, `radius`, `after`, `snap`, more allowed).
var cfg: Dictionary
var _speed: float
var _radius: float
var _after: float
var _snap: float
var _until := -INF


func _init(settings: Dictionary) -> void:
	cfg = settings
	_speed = cfg["speed"]
	_radius = cfg["radius"]
	_after = cfg["after"]
	_snap = maxf(float(cfg["snap"]), 1.0)


## Advances by [delta] s at time [now] with the figure [dist] m away.
## True if the angle changed.
func step(dist: float, now: float, delta: float) -> bool:
	if dist <= _radius:
		_until = now + _after
	var running := now < _until
	if not running and is_equal_approx(fposmod(angle, _snap), 0.0):
		return false
	var next := angle + _speed * delta
	if not running:
		var stop := ceilf(angle / _snap - 0.0001) * _snap
		next = minf(next, stop)
	angle = fposmod(next, 360.0)
	return true
