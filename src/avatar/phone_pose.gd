class_name PhonePose
extends SkeletonModifier3D
## Right arm and head for the phone, applied after the animation, so it also holds while
## walking. Directions are given for a figure facing +z (its right side is -x).

## Arm directions [upper, lower] when holding it loosely and when looking at it.
const HOLD: Array[Vector3] = [Vector3(-0.15, -0.97, 0.18), Vector3(0.05, -0.35, 0.94)]
const LOOK: Array[Vector3] = [Vector3(-0.15, -0.88, 0.45), Vector3(0.4, 0.5, 0.77)]
## Bend of neck and head while looking, rad.
const NECK_BEND := 0.2
const HEAD_BEND := 0.32
## Distance from the wrist to the middle of the fist, m.
const FIST := 0.09

## 0 = arm as animated, 1 = holding the phone.
var raise: float = 0.0
## 0 = held loosely, 1 = looking at it.
var glance: float = 0.0
## Root node of the avatar (used to convert wrist coordinates into avatar space).
var avatar_root: Node3D
## Where the right hand ends up, relative to the figure. Bone poses read outside this modifier
## are the animated ones without it.
var hand := Vector3.ZERO


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or raise <= 0.0:
		return
	var upper := HOLD[0].lerp(LOOK[0], glance).normalized()
	var lower := HOLD[1].lerp(LOOK[1], glance).normalized()
	_aim(sk, "RightUpperArm", "RightLowerArm", upper)
	_aim(sk, "RightLowerArm", "RightHand", lower)
	var figure := _figure()
	var wrist := _find_bone(sk, "RightHand")
	if figure != null and wrist >= 0:
		var at := sk.global_transform * sk.get_bone_global_pose(wrist).origin
		hand = figure.global_transform.affine_inverse() * at + lower * FIST
	LookModifier._add(sk, "Neck", Quaternion(Vector3.RIGHT, NECK_BEND * glance * raise))
	LookModifier._add(sk, "Head", Quaternion(Vector3.RIGHT, HEAD_BEND * glance * raise))


## Turns [param bone] so that it points to [param child] in direction [param direction] of the
## figure.
func _aim(sk: Skeleton3D, bone: String, child: String, direction: Vector3) -> void:
	var i := _find_bone(sk, bone)
	var c := _find_bone(sk, child)
	var figure := _figure()
	if i < 0 or c < 0 or figure == null:
		return
	var to_skeleton := sk.global_basis.orthonormalized().inverse() * figure.global_basis
	var target := (to_skeleton * direction).normalized()
	var pose := sk.get_bone_global_pose(i)
	var now := (sk.get_bone_global_pose(c).origin - pose.origin).normalized()
	var turned := Quaternion(now, target) * pose.basis.get_rotation_quaternion()
	var parent := sk.get_bone_parent(i)
	var base := Quaternion.IDENTITY
	if parent >= 0:
		base = sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := (base.inverse() * turned).normalized()
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(local, raise))


func _figure() -> Node3D:
	if avatar_root != null:
		return avatar_root
	var p := get_parent()
	if p == null or p.get_parent() == null:
		return null
	return p.get_parent().get_parent() as Node3D


static func _find_bone(sk: Skeleton3D, bone: String) -> int:
	var i := sk.find_bone(bone)
	return i if i >= 0 else sk.find_bone(V2Mapping.bone_name(bone))
