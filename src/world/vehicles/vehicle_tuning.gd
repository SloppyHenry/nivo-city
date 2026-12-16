class_name VehicleTuning
extends RefCounted
## Mounts tuning parts on a car scene with the fit values precomputed in Blender
## (`passwerte/Vehicle_<typ>_tuning.json`, named by the root extra `tuning_json`).
## No fitting logic here: load the part, hang it under its socket, set the transform.
## Rims go under the wheel nodes so they roll and steer; the wheel's own mesh is removed.

const PART_PATH := "res://assets/models/tuning/%s.glb"
const FIT_PATH := "res://assets/models/tuning/passwerte/%s"
const RIM := "felge"
## Meta on mounted parts: category (a new part replaces the old one).
const META := &"tuning_kategorie"

## Fit file name -> parts dictionary.
static var _fits: Dictionary = {}


## Part id -> fit entry for [param scene] (empty if the car is not tunable).
static func fit_values(scene: Node3D) -> Dictionary:
	var file := str(GlbMeta.extras(scene).get("tuning_json", ""))
	if file == "":
		return {}
	if not _fits.has(file):
		var parts: Variant = {}
		if FileAccess.file_exists(FIT_PATH % file):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIT_PATH % file))
			if data is Dictionary:
				parts = (data as Dictionary).get("teile", {})
		_fits[file] = parts if parts is Dictionary else {}
	return _fits[file]


## Mounts [param part_id] on [param scene]; false if it does not fit or is missing.
static func mount(scene: Node3D, part_id: String) -> bool:
	var fits := fit_values(scene)
	if not fits.has(part_id):
		push_error("VehicleTuning: %s does not fit" % part_id)
		return false
	var fit: Dictionary = fits[part_id]
	var packed := load(PART_PATH % part_id) as PackedScene
	if packed == null:
		push_error("VehicleTuning: missing part %s" % part_id)
		return false
	var kind := str(fit.get("kategorie", ""))
	_remove(scene, kind)
	var ok := _mount_rims(scene, packed, fit) if kind == RIM else _mount_one(scene, packed, fit)
	if ok:
		var names: Variant = fit.get("ausblenden", [])
		for n: Variant in names if names is Array else []:
			var node := _factory_part(scene, str(n))
			if node != null:
				node.visible = false
	return ok


## One part under its socket, with the transforms of its child nodes.
static func _mount_one(scene: Node3D, packed: PackedScene, fit: Dictionary) -> bool:
	var socket := scene.find_child(str(fit.get("socket", "")), true, false) as Node3D
	if socket == null:
		return false
	var part := _place(packed, fit, socket, fit.get("rotation", [0, 0, 0, 1]))
	var kids: Variant = fit.get("kinder", {})
	if kids is Dictionary:
		for n: Variant in kids:
			var child := part.find_child(str(n), true, false) as Node3D
			if child != null:
				child.transform = transform_of(kids[n] as Dictionary, kids[n]["rotation"])
	return true


## One rim per wheel socket, as a child of the matching wheel node.
static func _mount_rims(scene: Node3D, packed: PackedScene, fit: Dictionary) -> bool:
	var sockets: Variant = fit.get("sockets", [fit.get("socket", "")])
	var count := 0
	for s: Variant in sockets if sockets is Array else []:
		var wheel := _factory_part(scene, str(s).replace("SOCKET_Wheel_", "Wheel_Mesh_"))
		if wheel == null:
			continue
		var right := str(s).ends_with("R")
		_place(packed, fit, wheel, fit.get("rotation_rechts" if right else "rotation", []))
		if wheel is MeshInstance3D:
			(wheel as MeshInstance3D).mesh = null
		count += 1
	return count > 0


static func _place(packed: PackedScene, fit: Dictionary, parent: Node3D, rot: Variant) -> Node3D:
	var part := packed.instantiate() as Node3D
	part.set_meta(META, str(fit.get("kategorie", "")))
	parent.add_child(part)
	part.transform = transform_of(fit, rot)
	return part


## Transform from `position`, quaternion [param rot] (x, y, z, w) and `skalierung`.
static func transform_of(fit: Dictionary, rot: Variant) -> Transform3D:
	var p: Array = fit.get("position", [0.0, 0.0, 0.0])
	var r: Array = rot if rot is Array and (rot as Array).size() == 4 else [0.0, 0.0, 0.0, 1.0]
	var s: Array = fit.get("skalierung", [1.0, 1.0, 1.0])
	var q := Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3])).normalized()
	var basis := Basis(q) * Basis.from_scale(Vector3(float(s[0]), float(s[1]), float(s[2])))
	return Transform3D(basis, Vector3(float(p[0]), float(p[1]), float(p[2])))


## A factory node by its Blender name (`Wheel_Mesh_FL`, `Spoiler_Rear`).
static func _factory_part(scene: Node3D, blender_name: String) -> Node3D:
	var names: Variant = GlbMeta.json_extra(scene, &"tuning_knoten_json")
	var game := blender_name
	if names is Dictionary:
		game = str((names as Dictionary).get(blender_name, blender_name))
	return scene.find_child(game, true, false) as Node3D


## Frees mounted parts of [param kind] (a new part of that kind follows).
static func _remove(scene: Node3D, kind: String) -> void:
	var old: Array[Node] = []
	for n: Node in scene.find_children("*", "Node3D", true, false):
		if n.has_meta(META) and str(n.get_meta(META)) == kind:
			old.append(n)
	for n: Node in old:
		n.get_parent().remove_child(n)
		n.free()
