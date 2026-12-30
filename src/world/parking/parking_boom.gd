class_name ParkingBoom
extends Node3D
## One barrier of a car park: the outdoor model with its boom on a joint. The server says
## whether it is wanted open ([member wanted]); the movement is only a picture.

const FAR_M := 170.0
## Parts of the model that are not shown here.
const SKIP: Array[String] = ["_fern", "_schnee"]
const BOOM := "_baum"

## Number of the barrier in the state of the site.
var gate := 0
var wanted := false
var _joint: Node3D = null
var _open := 0.0
var _angle := 0.0
var _seconds := 1.4


## The barrier model [param scene] at [param xf].
static func create(scene: PackedScene, xf: Transform3D) -> ParkingBoom:
	var out := ParkingBoom.new()
	out.transform = xf
	var root := scene.instantiate() as Node3D
	out.add_child(root)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.visibility_range_end = FAR_M
		if SKIP.any(func(s: String) -> bool: return String(mi.name).ends_with(s)):
			mi.visible = false
		elif String(mi.name).ends_with(BOOM):
			out._take_joint(mi)
	return out


## A boom that is a part of the car park itself: node [param mi] of its model at [param xf].
static func of_part(mi: MeshInstance3D, xf: Transform3D) -> ParkingBoom:
	var out := ParkingBoom.new()
	out.transform = xf
	var copy := MeshInstance3D.new()
	copy.mesh = mi.mesh
	copy.visibility_range_end = FAR_M
	copy.set_meta(&"extras", GlbMeta.extras(mi))
	out.add_child(copy)
	out._take_joint(copy)
	return out


func _take_joint(boom: MeshInstance3D) -> void:
	var extras := GlbMeta.extras(boom)
	_joint = boom
	_angle = -deg_to_rad(float(extras.get("oeffnen_grad", -86.0)))
	_seconds = maxf(float(extras.get("dauer_s", _seconds)), 0.1)


## 0 down, 1 up.
func opening() -> float:
	return _open


func _process(delta: float) -> void:
	var goal := 1.0 if wanted else 0.0
	if _open == goal or _joint == null:
		return
	_open = move_toward(_open, goal, delta / _seconds)
	var t := _open * _open * (3.0 - 2.0 * _open)
	_joint.rotation = Vector3(0.0, 0.0, _angle * t)
