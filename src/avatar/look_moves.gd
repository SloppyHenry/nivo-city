class_name LookMoves
extends RefCounted
## Runs of look movements (chest, neck, head) through the [LookModifier]: one run at a time,
## step after step. Used by [AvatarMotion] for reactions and idle gestures.

## Modifier of the figure; null = it has none, then only the times count.
var look: LookModifier

var _owner: Node
var _tween: Tween


func _init(owner: Node) -> void:
	_owner = owner


## Drops the current run and begins a new one.
func start() -> void:
	if _tween:
		_tween.kill()
	_tween = _owner.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Next step: turns to these angles (radians) in [param t] seconds.
func to(chest: float, neck: float, head: float, roll: float, yaw: float, t: float) -> void:
	if look == null:
		return
	_tween.set_parallel(true)
	_tween.tween_property(look, "chest_pitch", chest, t)
	_tween.tween_property(look, "neck_pitch", neck, t)
	_tween.tween_property(look, "head_pitch", head, t)
	_tween.tween_property(look, "head_roll", roll, t)
	_tween.tween_property(look, "head_yaw", yaw, t)
	_tween.set_parallel(false)


## Next step: straight ahead again.
func straight(t: float) -> void:
	to(0.0, 0.0, 0.0, 0.0, 0.0, t)


## Next step: holds the look for [param t] seconds.
func hold(t: float) -> void:
	_tween.tween_interval(t)


## Next step: calls [param what].
func then(what: Callable) -> void:
	_tween.tween_callback(what)


## The look steps of a gesture ([IdleGestures], `blick`): five angles and times each.
func steps(list: Array) -> void:
	for step: Array in list:
		to(step[0], step[1], step[2], step[3], step[4], maxf(0.05, step[5]))
		if float(step[6]) > 0.0:
			hold(float(step[6]))


## Seconds the look steps [param list] take.
static func length(list: Array) -> float:
	var total := 0.0
	for step: Array in list:
		total += float(step[5]) + float(step[6])
	return total


## Shivers while [param on].
func shiver(on: bool) -> void:
	if look != null:
		look.tremble = 1.0 if on else 0.0
