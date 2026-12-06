class_name BuildSceneNodes
extends RefCounted
## Small helpers for the scene nodes created by the build mode.


## Attaches a named node to the 3D parent node.
static func add(parent: Node3D, node: Node, node_name: String) -> void:
	node.name = node_name
	parent.add_child(node)
