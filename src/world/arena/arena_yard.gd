class_name ArenaYard
extends Node3D
## The trucks at the ramps behind the hall, from the list `fahrzeuge_json` of the model
## [{modell, x, y, z, grad}] (Blender axes): vehicles of the game that only stand there.

const FOLDER := "fahrzeuge/"


static func create(list: Array) -> ArenaYard:
	var out := ArenaYard.new()
	out.name = "Lieferhof"
	for v: Dictionary in list:
		var path := BuildingAssets.path(FOLDER + str(v["modell"]))
		if ResourceLoader.exists(path):
			out._park((load(path) as PackedScene).instantiate() as Node3D, v)
	return out


func _park(vehicle: Node3D, v: Dictionary) -> void:
	add_child(vehicle)
	vehicle.position = Vector3(float(v["x"]), float(v["z"]), -float(v["y"]))
	vehicle.rotation.y = deg_to_rad(float(v["grad"]))
	for light: Node in vehicle.find_children("*", "Light3D", true, false):
		light.queue_free()
	var box := _bounds(vehicle, Transform3D.IDENTITY)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = box.size
	shape.position = box.get_center()
	var body := StaticBody3D.new()
	body.add_child(shape)
	vehicle.add_child(body)


## Box around all meshes under [param node], in the space [param xf] leads to.
static func _bounds(node: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out = xf * (node as MeshInstance3D).mesh.get_aabb()
	for child: Node in node.get_children():
		if child is Node3D:
			var part := _bounds(child, xf * (child as Node3D).transform)
			if part.size != Vector3.ZERO:
				out = part if out.size == Vector3.ZERO else out.merge(part)
	return out
