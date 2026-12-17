class_name AvatarHeadphones
extends Node
## Headphones of a figure: both hands go to the ears, the headphones appear on the head (the
## figure's hat model for headphones), the hands come down. Taking them off runs the same way.
## A figure whose look already has headphones keeps them and does not move.

## Seconds of the whole move; the headphones switch at the middle.
const DURATION := 1.1
const UP := 0.35

var pose := HeadphonePose.new()
var _avatar: Avatar
var _worn: bool = false
## Seconds since the move started, < 0 = no move.
var _since: float = -1.0
var _switched: bool = false


func setup(avatar: Avatar) -> void:
	_avatar = avatar
	pose.avatar_root = avatar
	set_process(false)


## Moves the pose modifier onto [param skeleton] when the avatar swaps its rig.
func rebind(skeleton: Skeleton3D) -> void:
	if skeleton == null or pose.get_parent() == skeleton:
		return
	if pose.get_parent() != null:
		pose.get_parent().remove_child(pose)
	skeleton.add_child(pose)


## Puts the headphones on or takes them off; [param animate] false switches at once (on
## loading, or for figures appearing).
func wear(on: bool, animate: bool) -> void:
	if on == _worn:
		return
	_worn = on
	if not animate or _own() or _avatar.config == null:
		_avatar.set_headphones(on)
		return
	_since = 0.0
	_switched = false
	set_process(true)


func is_worn() -> bool:
	return _worn


## Arm weight [param since] seconds into the move: up, hold at the ears, down.
static func weight(since: float) -> float:
	if since < 0.0 or since >= DURATION:
		return 0.0
	var down := DURATION - since
	return clampf(minf(since, down) / UP, 0.0, 1.0)


func _process(delta: float) -> void:
	_since += delta
	pose.raise = weight(_since)
	if not _switched and _since >= DURATION * 0.5:
		_switched = true
		_avatar.set_headphones(_worn)
	if _since >= DURATION:
		_since = -1.0
		pose.raise = 0.0
		set_process(false)


## The look itself has headphones: nothing to put on.
func _own() -> bool:
	return str(_avatar.config.parts.get("kopfbedeckung", "")) == "kopfhoerer"
