class_name RidePlaza
extends Node3D
## Benches, lamps and flowers on the plaza of a ride, from the pieces of the city: root extra
## `ausstattung_json` of its model, {"teile": [key, …], "orte": [[teil, x, y, z, grad], …]} in
## Blender metres.

const EXTRA := &"ausstattung_json"
const SHOW_M := 140.0
const SKIP: PackedStringArray = ["_fern", "_mitte", "_schnee"]
## What one walks into is a box of the piece up to this height (m), a pole no wider than that.
const HIGH := 1.2
const POLE := 0.3
const LAMP := "laterne"


static func of(model: Node3D) -> RidePlaza:
	var out := RidePlaza.new()
	out.name = "Ausstattung"
	var list: Variant = GlbMeta.json_extra(model, EXTRA)
	if list is Dictionary:
		var names: Array = list["teile"]
		for i: int in names.size():
			var places: Array = (list["orte"] as Array).filter(
				func(o: Array) -> bool: return int(o[0]) == i
			)
			out._add(str(names[i]), places)
	return out


func _add(key: String, places: Array) -> void:
	var scene := RideModel.open(key)
	if scene == null or places.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = GlbFlattener.flatten(scene, SKIP, true)
	mm.instance_count = places.size()
	scene.free()
	var body := StaticBody3D.new()
	var box := _solid(key, mm.mesh.get_aabb())
	var shape := BoxShape3D.new()
	shape.size = box.size
	for i: int in places.size():
		var o: Array = places[i]
		var turn := Basis(Vector3.UP, deg_to_rad(float(o[4])))
		var xf := Transform3D(turn, Vector3(o[1], o[3], -float(o[2])))
		mm.set_instance_transform(i, xf)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf.translated_local(box.get_center())
		body.add_child(cs)
	add_child(body)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = SHOW_M
	add_child(mi)


static func _solid(key: String, box: AABB) -> AABB:
	box.size.y = minf(box.size.y, HIGH)
	if key.contains(LAMP):
		return AABB(Vector3(-POLE * 0.5, 0.0, -POLE * 0.5), Vector3(POLE, HIGH, POLE))
	return box
