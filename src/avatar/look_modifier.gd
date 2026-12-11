class_name LookModifier
extends SkeletonModifier3D
## Adds extra rotations to chest, neck and head after the animation
## (looking down at oneself, mirror moment). Axes as in the Blender README: X+ = bend forward.

## Vorbeugen in Radiant.
var chest_pitch: float = 0.0
var neck_pitch: float = 0.0
var head_pitch: float = 0.0
## Tilt and turn the head sideways (mirror).
var head_roll: float = 0.0
var head_yaw: float = 0.0


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	_add(sk, "Chest", Quaternion(Vector3.RIGHT, chest_pitch))
	_add(sk, "Neck", Quaternion(Vector3.RIGHT, neck_pitch))
	var head := Quaternion(Vector3.UP, head_yaw) * Quaternion(Vector3.FORWARD, head_roll)
	_add(sk, "Head", head * Quaternion(Vector3.RIGHT, head_pitch))


static func _add(sk: Skeleton3D, bone: String, q: Quaternion) -> void:
	var i: int = sk.find_bone(bone)
	if i < 0:
		i = sk.find_bone(V2Mapping.bone_name(bone))
	if i >= 0:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * q)
