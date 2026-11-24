class_name BuildSceneNodes
extends RefCounted
## Kleine Helfer für die vom Bau-Modus erzeugten Szenenknoten.


## Knoten mit Namen an den 3D-Elternknoten hängen.
static func add(parent: Node3D, node: Node, node_name: String) -> void:
	node.name = node_name
	parent.add_child(node)
