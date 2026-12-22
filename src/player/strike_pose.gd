class_name StrikePose
extends SkeletonModifier3D
## Arms of the player's figure while punching (right arm) or shoving (both), on top of
## whatever clip runs, so it also works while walking.

const TIME := 0.36
## Share of the time until the arm is out.
const OUT := 0.33

var _left := 0.0
var _punch := true


func _ready() -> void:
	active = false


func start(punch: bool) -> void:
	_punch = punch
	_left = TIME
	active = true


func _process_modification_with_delta(delta: float) -> void:
	_left -= delta
	var sk := get_skeleton()
	if _left <= 0.0 or sk == null:
		active = false
		return
	var k := 1.0 - _left / TIME
	# Fast out, slower back.
	var out := k / OUT if k < OUT else 1.0 - (k - OUT) / (1.0 - OUT)
	_bend(sk, "UpperArm.R", 1.45 * out)
	_bend(sk, "LowerArm.R", 0.9 * (1.0 - out) if _punch else 0.2 * out)
	if _punch:
		_bend(sk, "LowerArm.L", 1.2 * out)
	else:
		_bend(sk, "UpperArm.L", 1.45 * out)
		_bend(sk, "LowerArm.L", 0.2 * out)


static func _bend(sk: Skeleton3D, bone: String, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i >= 0:
		var q := sk.get_bone_pose_rotation(i)
		sk.set_bone_pose_rotation(i, q * Quaternion(Vector3.RIGHT, angle))
