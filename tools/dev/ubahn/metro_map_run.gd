extends SceneTree
## Saves the subway test map (`user://karten/ubahn_probe`), for the server of `metro_two.sh`.


func _initialize() -> void:
	var dir: String = load("res://tools/dev/ubahn/metro_map.gd").call("use")
	print("UBAHN Karte %s" % dir)
	quit(0 if not dir.is_empty() else 1)
