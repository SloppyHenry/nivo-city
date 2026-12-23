class_name PetProps
extends RefCounted
## The pet corner of an apartment: the shelter's sign for the wall and a basket with a bowl.

const DIR := "res://assets/models/innen/tierecke/%s.glb"
const BOWL_OFFSET := Vector3(0.6, 0.0, 0.0)


## The shelter's sign, readable from +z: its back at z 0, its middle at the origin.
static func notice() -> Node3D:
	var root := _holder("TierheimAushang")
	_add(root, "tierheim_schild", Vector3.ZERO, PI)
	return root


## Basket with a cushion and a filled bowl beside it, on the floor.
static func basket() -> Node3D:
	var root := _holder("Koerbchen")
	_add(root, "tierkoerbchen", Vector3.ZERO)
	_add(root, "tiernapf", BOWL_OFFSET)
	return root


static func _holder(title: String) -> Node3D:
	var root := Node3D.new()
	root.name = title
	return root


static func _add(root: Node3D, model: String, at: Vector3, yaw := 0.0) -> void:
	var node := NearModel.spawn(DIR % model)
	if node == null:
		return
	node.position = at
	node.rotation.y = yaw
	root.add_child(node)
