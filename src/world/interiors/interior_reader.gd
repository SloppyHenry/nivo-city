class_name InteriorReader
extends RefCounted
## Copies the mesh data of a model back from the graphics memory, on the main
## thread and a few surfaces per frame. Read from a worker thread all requests
## pile up in single frames (stutter). The worker then builds from [member read].

## Mesh -> [[arrays, material], …] as [method InteriorMesh.surfaces] returns it.
var read: Dictionary = {}

var _todo: Array[ArrayMesh] = []
var _next := 0
var _surfaces: Array = []


func _init(scene: PackedScene) -> void:
	if scene == null:
		return
	var root := scene.instantiate()
	var inner := InteriorMesh.part(root, InteriorMesh.INNEN)
	var shell := InteriorMesh.part(root, InteriorMesh.AUSSEN)
	for mesh: ArrayMesh in [inner, shell]:
		if mesh != null:
			_todo.append(mesh)
	if inner == null:
		for node: Node in root.find_children("*_fern", "MeshInstance3D", true, false):
			node.free()
		for mesh: ArrayMesh in InteriorMesh.all_meshes(root):
			if not _todo.has(mesh):
				_todo.append(mesh)
	root.free()


## Reads surfaces until [budget_usec] is used up; true when all are read.
func step(budget_usec: int) -> bool:
	var until := Time.get_ticks_usec() + budget_usec
	while not _todo.is_empty():
		var mesh := _todo[0]
		if _next < mesh.get_surface_count():
			_surfaces.append([mesh.surface_get_arrays(_next), mesh.surface_get_material(_next)])
			_next += 1
		else:
			read[mesh] = _surfaces
			_todo.pop_front()
			_surfaces = []
			_next = 0
		if Time.get_ticks_usec() >= until:
			break
	return _todo.is_empty()
