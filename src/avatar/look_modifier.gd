class_name LookModifier
extends SkeletonModifier3D
## Legt nach der Animation zusätzliche Drehungen auf Brust, Hals und Kopf
## (an sich herunterschauen, Spiegel-Moment). Achsen laut Blender-README: X+ = nach vorn beugen.

## Vorbeugen in Radiant.
var chest_pitch: float = 0.0
var neck_pitch: float = 0.0
var head_pitch: float = 0.0
## Kopf seitlich neigen und drehen (Spiegel).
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
	if i >= 0:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * q)
