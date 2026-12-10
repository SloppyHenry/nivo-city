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


func _init(scene: PackedScene, model_key := "") -> void:
	if scene == null or InteriorBake.exists(model_key):
		return  # baked: the thread reads the file, nothing to copy here
	var root := scene.instantiate()
	for pair: Array in InteriorBake.needed(root):
		if not _todo.has(pair[1]):
			_todo.append(pair[1])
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
