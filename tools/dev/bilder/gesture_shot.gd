extends SceneTree
## Shows talking and eating citizens (voxel left, smooth right) and saves
## .tmp/shots/gesten_<n>.png. Aufruf: godot --path . -s res://tools/dev/bilder/gesture_shot.gd


func _process(_delta: float) -> bool:
	if root.get_node_or_null("Gesten") == null:
		var n: Node3D = load("res://tools/dev/bilder/gesture_scene.gd").new()
		n.name = "Gesten"
		root.add_child(n)
	return false
