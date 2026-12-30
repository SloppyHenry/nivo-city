class_name LiftFacing
extends RefCounted
## Which way the cabin doors of a building's elevators look.

## Door leaves of the shaft: floor, elevator, half.
const LEAF := "_lifttuer_e\\d+_(\\d+)_[lr]$"


## Directions for the cabins at [param lifts]: where the model hangs its shaft doors, without
## them toward the nearest of [param rooms] on the ground floor that is not around the cabin.
static func of(root: Node3D, lifts: Array[Vector3], rooms: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var doors := _doors(root)
	for i: int in lifts.size():
		var side: Vector3 = _toward_door(lifts[i], doors.get(i + 1, []))
		out.append(side if side != Vector3.ZERO else _toward_room(lifts[i], rooms))
	return out


## Middle and width of every shaft door leaf, by elevator (1, 2, …).
static func _doors(root: Node3D) -> Dictionary:
	var out := {}
	var pattern := RegEx.create_from_string(LEAF)
	for node: Node in root.find_children("*_lifttuer_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var hit := pattern.search(mi.name)
		if hit == null or mi.mesh == null:
			continue
		var box := mi.mesh.get_aabb()
		var at := InteriorModel._local_pos(root, mi) + box.get_center()
		var list: Array = out.get_or_add(int(hit.get_string(1)), [])
		list.append([at, box.size.x >= box.size.z])
	return out


static func _toward_door(lift: Vector3, leaves: Array) -> Vector3:
	var sum := Vector2.ZERO
	for leaf: Array in leaves:
		var d: Vector3 = (leaf[0] as Vector3) - lift
		sum += Vector2(0.0, d.z) if bool(leaf[1]) else Vector2(d.x, 0.0)
	if absf(sum.x) < 0.01 and absf(sum.y) < 0.01:
		return Vector3.ZERO
	return _axis(sum)


static func _toward_room(lift: Vector3, rooms: Array) -> Vector3:
	var best := Vector3.FORWARD
	var best_d := INF
	for r: Dictionary in rooms:
		var c := InteriorLights.room_center(r)
		var d := Vector2(c.x - lift.x, c.z - lift.z)
		if int(r.get("etage", 0)) != 0 or d.length() < 0.8 or d.length() >= best_d:
			continue
		best_d = d.length()
		best = _axis(d)
	return best


static func _axis(d: Vector2) -> Vector3:
	return Vector3(signf(d.x), 0, 0) if absf(d.x) > absf(d.y) else Vector3(0, 0, signf(d.y))
