class_name RemoteHop
extends RefCounted
## Jumps of another player's figure: the server counts them ([JumpRules]); a new count lifts the
## body in the same arc as the own one ([AvatarJump]).

var _jump := AvatarJump.new()
## Count of the last report; -1 before the first one, which only tells of earlier jumps.
var _known := -1
var _due := false


func report(count: int) -> void:
	_due = _due or _known >= 0 and count != _known
	_known = count


## Moves [param body] by [param delta] s; [param allowed] = on foot, dry and visible.
func show_on(body: Avatar, delta: float, allowed: bool) -> void:
	allowed = allowed and not body.motion.is_sitting()
	if _due and _jump.start(allowed):
		body.motion.jump()
		_due = false
	_due = _due and allowed  # one that comes early waits for the landing
	if _jump.grounded():
		_jump.step(delta)
		return
	var landed := _jump.step(delta)
	body.position.y = _jump.height
	if landed:
		body.motion.land()
