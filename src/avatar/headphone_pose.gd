class_name HeadphonePose
extends PhonePose
## Both hands to the ears, applied after the animation: putting headphones on or taking them
## off. Directions are given for a figure facing +z (its right side is -x).

## Right arm [upper, lower]; the left arm is mirrored.
const EARS: Array[Vector3] = [Vector3(-0.72, 0.45, 0.15), Vector3(0.55, 0.82, 0.08)]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or raise <= 0.0:
		return
	var mirror := Vector3(-1.0, 1.0, 1.0)
	_aim(sk, "RightUpperArm", "RightLowerArm", EARS[0].normalized())
	_aim(sk, "RightLowerArm", "RightHand", EARS[1].normalized())
	_aim(sk, "LeftUpperArm", "LeftLowerArm", (EARS[0] * mirror).normalized())
	_aim(sk, "LeftLowerArm", "LeftHand", (EARS[1] * mirror).normalized())
