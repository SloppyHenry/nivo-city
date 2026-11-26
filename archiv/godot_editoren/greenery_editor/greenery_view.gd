class_name GreeneryView
extends Node3D
## Zeigt Bepflanzung: MultiMesh je Modell, Bodenflächen und Umrisslinien.

var _object_nodes: Array[Node] = []
var _ground_node: MeshInstance3D = null
var _outline_nodes: Array[Node] = []


func show_objects(objs: Array[Dictionary]) -> void:
	for n: Node in _object_nodes:
		if n.get_parent() == self:
			remove_child(n)
		n.free()
	_object_nodes.clear()
	var by_key := {}
	for obj: Dictionary in objs:
		var key := str(obj.get("key", ""))
		if key.is_empty():
			continue
		if not by_key.has(key):
			by_key[key] = [] as Array[Transform3D]
		(by_key[key] as Array[Transform3D]).append(GreeneryGenerator.to_transform(obj))
	for key: String in by_key:
		var mm := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = BuildingAssets.near_mesh(key)
		var transforms: Array[Transform3D] = by_key[key]
		multi.instance_count = transforms.size()
		for i: int in transforms.size():
			multi.set_instance_transform(i, transforms[i])
		mm.multimesh = multi
		add_child(mm)
		_object_nodes.append(mm)


func show_ground(areas: Array[Dictionary]) -> void:
	if _ground_node != null:
		if _ground_node.get_parent() == self:
			remove_child(_ground_node)
		_ground_node.free()
		_ground_node = null
	var mesh := GreeneryPlacements.ground_mesh(areas)
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	_ground_node = mi


func show_outlines(areas: Array[Dictionary], color: Color) -> void:
	for n: Node in _outline_nodes:
		if n.get_parent() == self:
			remove_child(n)
		n.free()
	_outline_nodes.clear()
	var imm := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var has_any := false
	var verts := PackedVector3Array()
	for area: Dictionary in areas:
		var pts := GreeneryData.points_of(area)
		var shape := str(area.get("shape", "polygon"))
		if pts.size() < 2:
			continue
		for i: int in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			if shape == "line" and i == pts.size() - 1:
				continue
			verts.append(Vector3(a.x, 0.05, a.y))
			verts.append(Vector3(b.x, 0.05, b.y))
			has_any = true
	if not verts.is_empty():
		imm.surface_begin(Mesh.PRIMITIVE_LINES)
		for v: Vector3 in verts:
			imm.surface_add_vertex(v)
		imm.surface_end()
	if not has_any:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = imm
	mi.material_override = mat
	add_child(mi)
	_outline_nodes.append(mi)


func show_area_outlines(areas: Array[Dictionary], color: Color) -> void:
	show_outlines(areas, color)


func clear() -> void:
	for n: Node in _object_nodes:
		if n.get_parent() == self:
			remove_child(n)
		n.free()
	_object_nodes.clear()
	if _ground_node != null:
		if _ground_node.get_parent() == self:
			remove_child(_ground_node)
		_ground_node.free()
		_ground_node = null
	for n: Node in _outline_nodes:
		if n.get_parent() == self:
			remove_child(n)
		n.free()
	_outline_nodes.clear()
	for c: Node in get_children():
		if c.get_parent() == self:
			remove_child(c)
		c.free()
