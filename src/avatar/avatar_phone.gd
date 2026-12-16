class_name AvatarPhone
extends Node3D
## The phone of a figure: take it out, glance at it, keep holding it, put it away.

## Seconds to raise or lower the arm.
const MOVE := 0.4
## Seconds of looking at it after taking it out.
const GLANCE := 1.6
## The screen faces the figure's head, tilted up.
const TILT := Vector3(-0.7, PI, 0.0)

var pose := PhonePose.new()
var _avatar: Node3D
var _prop := MeshInstance3D.new()
var _look: Dictionary = {}
var _shown_unfolded := false
var _open := false
var _since := 0.0


## Adds the phone to [param avatar] with the skeleton [param skeleton].
func setup(avatar: Node3D, skeleton: Skeleton3D) -> void:
	_avatar = avatar
	pose.avatar_root = avatar
	if skeleton != null:
		skeleton.add_child(pose)
	_prop.top_level = true
	_prop.visible = false
	add_child(_prop)
	set_process(false)


## Moves the pose modifier onto [param skeleton] when the avatar swaps its rig style.
func rebind(skeleton: Skeleton3D) -> void:
	if skeleton == null or pose.get_parent() == skeleton:
		return
	if pose.get_parent() != null:
		pose.get_parent().remove_child(pose)
	skeleton.add_child(pose)


## [param look] {modell, farbe, huelle?} while the app is open, {} puts the phone away.
func show_phone(look: Dictionary) -> void:
	var open := not look.is_empty()
	if open and look != _look:
		_look = look.duplicate(true)
		_prop.mesh = null
	if open != _open:
		_open = open
		_since = 0.0
		set_process(true)


## How far the arm is up and how much the figure looks at the phone, [param since] seconds
## after opening or closing: Vector2(raise, glance).
static func weights(open: bool, since: float) -> Vector2:
	if not open:
		return Vector2(1.0 - clampf(since / MOVE, 0.0, 1.0), 0.0)
	var raise := clampf(since / MOVE, 0.0, 1.0)
	var glance := minf(raise, clampf((MOVE + GLANCE - since) / MOVE, 0.0, 1.0))
	return Vector2(raise, glance)


func _process(delta: float) -> void:
	_since += delta
	var w := weights(_open, _since)
	pose.raise = w.x
	pose.glance = w.y
	_prop.visible = w.x > 0.4 and not _look.is_empty()
	if not _open and w.x <= 0.0:
		set_process(false)
		_look = {}
		return
	if not _prop.visible:
		return
	var unfolded := w.y > 0.5
	if _prop.mesh == null or unfolded != _shown_unfolded:
		_shown_unfolded = unfolded
		_prop.mesh = PhoneProp.build(_look, unfolded)
	var basis_now := _avatar.global_basis.orthonormalized() * Basis.from_euler(TILT)
	var hand := _avatar.global_transform * pose.hand
	_prop.global_transform = Transform3D(basis_now, hand + basis_now.z * 0.03)
