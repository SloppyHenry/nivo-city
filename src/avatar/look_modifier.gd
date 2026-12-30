class_name LookModifier
extends SkeletonModifier3D
## Adds extra rotations to chest, neck and head after the animation
## (looking down at oneself, mirror moment). Axes as in the Blender README: X+ = bend forward.

## Shiver amplitude (rad) and rate (Hz).
const TREMBLE_AMP := 0.035
const TREMBLE_HZ := 14.0
## Share of [member lean] the head takes back.
const HEAD_LEVEL := 0.5

## Leaning forward from the hips, with the head kept level (rad).
var lean: float = 0.0
## Vorbeugen in Radiant.
var chest_pitch: float = 0.0
var neck_pitch: float = 0.0
var head_pitch: float = 0.0
## Tilt and turn the head sideways (mirror).
var head_roll: float = 0.0
var head_yaw: float = 0.0
## Shivering 0..1: a fast small shake of chest and head (cold).
var tremble: float = 0.0


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	var shake := 0.0
	if tremble > 0.0:
		var t := Time.get_ticks_msec() * 0.001 * TREMBLE_HZ * TAU
		shake = tremble * TREMBLE_AMP * sin(t)
	if lean != 0.0:
		_add(sk, "Spine", Quaternion(Vector3.RIGHT, lean))
	var chest := Quaternion(Vector3.FORWARD, shake) * Quaternion(Vector3.RIGHT, chest_pitch)
	_add(sk, "Chest", chest)
	_add(sk, "Neck", Quaternion(Vector3.RIGHT, neck_pitch))
	var head := Quaternion(Vector3.UP, head_yaw) * Quaternion(Vector3.FORWARD, head_roll - shake)
	_add(sk, "Head", head * Quaternion(Vector3.RIGHT, head_pitch - lean * HEAD_LEVEL))


static func _add(sk: Skeleton3D, bone: String, q: Quaternion) -> void:
	var i: int = sk.find_bone(bone)
	if i < 0:
		i = sk.find_bone(V2Mapping.bone_name(bone))
	if i >= 0:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * q)
