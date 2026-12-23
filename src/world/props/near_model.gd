class_name NearModel
extends RefCounted
## Loads a small GLB for use close to the camera: only its near meshes, the coarse `_fern`
## parts are removed.


## A new node of the model at [param path]; null if it cannot be loaded.
static func spawn(path: String) -> Node3D:
	var packed := load(path) as PackedScene
	var node := packed.instantiate() as Node3D if packed != null else null
	if node != null:
		for far: Node in node.find_children("*_fern", "", true, false):
			far.free()
	return node
