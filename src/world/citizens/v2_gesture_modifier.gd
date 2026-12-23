class_name V2GestureModifier
extends SkeletonModifier3D
## Arm gestures on top of the Idle clip of the smooth citizen body (the Quaternius clips
## have none): talking hands and eating (hand to mouth now and then). Runs after the
## AnimationPlayer has posed the skeleton.

## Reactions that move the arms.
const ARM_REACTIONS: Array[int] = [
	CitizenReact.FILM,
	CitizenReact.SHOUT,
	CitizenReact.PLAY,
	CitizenReact.HAIL,
	CitizenReact.SMOKE,
	CitizenReact.SCARED,
	CitizenReact.HOP,
	CitizenReact.BACK
]

## 0 none, else [constant CitizenBody.TALK], [constant CitizenBody.EAT] or
## [constant CitizenBody.LOOK].
var gesture: int = 0
## Reaction on top ([CitizenReact]): fist or phone up, head turned by [member head_turn] (rad).
var react: int = 0
var head_turn: float = 0.0
var _turn: float = 0.0
## Fades the gesture in and out (0 to 1).
var _blend: float = 0.0
var _seed: float = 0.0
var _bones := {}


func _ready() -> void:
	_seed = float(get_instance_id() % 97)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var arms := gesture != 0 or react in ARM_REACTIONS
	_blend = move_toward(
		_blend, 1.0 if arms else 0.0, (8.0 if CitizenReact.frightened(react) else 3.0) * delta
	)
	_turn = move_toward(_turn, head_turn, 4.0 * delta)
	if absf(_turn) > 0.01:
		_twist(sk, "Head", _turn)
	if _blend <= 0.0:
		return
	var t := Time.get_ticks_msec() * 0.001 + _seed
	var upper_r := 0.0
	var lower_r := 0.0
	var upper_l := 0.0
	var lower_l := 0.0
	if react == CitizenReact.PLAY:
		# Left hand on the neck, right hand strumming.
		upper_l = 0.75
		lower_l = 1.5 + sin(t * 1.1) * 0.12
		upper_r = 0.3
		lower_r = 1.25 + sin(t * 9.0) * 0.18
	elif react == CitizenReact.HAIL:
		# One arm high, waving.
		upper_r = 2.6 + sin(t * 5.0) * 0.12
		lower_r = 0.35 + sin(t * 5.0) * 0.45
	elif react == CitizenReact.SMOKE:
		# Cigarette beside the body, every few seconds a slow drag.
		var drag := smoothstep(0.55, 0.9, sin(t * 0.9))
		upper_r = lerpf(0.2, 0.75, drag)
		lower_r = lerpf(0.75, 2.2, drag)
		lower_l = 0.25
	elif gesture == CitizenBody.TALK:
		upper_r = 0.2 + sin(t * 3.1) * 0.15
		lower_r = 0.8 + sin(t * 4.3) * 0.3
		upper_l = 0.15 + sin(t * 2.3 + 1.0) * 0.1
		lower_l = 0.7 + sin(t * 3.7 + 2.0) * 0.25
	elif gesture == CitizenBody.EAT:
		var bite := clampf(sin(t * 1.3) * 2.0 - 1.0, 0.0, 1.0)
		upper_l = 0.1
		lower_l = 0.8
		upper_r = lerpf(0.25, 0.7, bite)
		lower_r = lerpf(1.0, 2.2, bite)
	elif gesture == CitizenBody.LOOK:
		# Phone in the right hand in front of the chest, head a little down.
		upper_r = 0.35
		lower_r = 1.7
		upper_l = 0.05
		lower_l = 0.3 + sin(t * 0.7) * 0.05
		_bend(sk, "Head", 0.3)
	elif react == CitizenReact.FILM:
		# Phone held up high in both hands.
		upper_r = 1.2
		lower_r = 1.4
		upper_l = 1.1
		lower_l = 1.3
	elif react == CitizenReact.SHOUT:
		# Fist raised and shaken.
		upper_r = 2.4 + sin(t * 14.0) * 0.25
		lower_r = 1.2 + sin(t * 14.0 + 1.0) * 0.3
	elif react == CitizenReact.SCARED or react == CitizenReact.HOP:
		# Both hands thrown up.
		upper_r = 1.9 + sin(t * 17.0) * 0.12
		lower_r = 0.9
		upper_l = 1.7 + sin(t * 15.0) * 0.12
		lower_l = 1.1
	elif react == CitizenReact.BACK:
		# Hands held out in front, warding off.
		upper_r = 1.3
		lower_r = 0.5
		upper_l = 1.2
		lower_l = 0.6
	_bend(sk, "UpperArm.R", upper_r)
	_bend(sk, "LowerArm.R", lower_r)
	_bend(sk, "UpperArm.L", upper_l)
	_bend(sk, "LowerArm.L", lower_l)


## Turns bone [param bone] forward by [param angle] (rad) around its own X axis.
func _bend(sk: Skeleton3D, bone: String, angle: float) -> void:
	if not _bones.has(bone):
		_bones[bone] = sk.find_bone(bone)
	var i: int = _bones[bone]
	if i < 0:
		return
	var q := sk.get_bone_pose_rotation(i)
	sk.set_bone_pose_rotation(i, q * Quaternion(Vector3.RIGHT, angle * _blend))


## Turns bone [param bone] around the up axis by [param angle] (rad), not blended.
func _twist(sk: Skeleton3D, bone: String, angle: float) -> void:
	if not _bones.has(bone):
		_bones[bone] = sk.find_bone(bone)
	var i: int = _bones[bone]
	if i < 0:
		return
	var q := sk.get_bone_pose_rotation(i)
	sk.set_bone_pose_rotation(i, q * Quaternion(Vector3.UP, angle))
