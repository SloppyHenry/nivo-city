extends SceneTree
## Writes res://resources/world/solid_shapes.json ([SolidShapes]) from the street models.
## Run after changing trees or street, park and square furniture.
## Call: godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/solid_shapes.gd


func _initialize() -> void:
	var n: int = (load("res://src/world/solid/solid_shapes.gd") as GDScript).call(&"write")
	print("SOLID_SHAPES Modelle=%d" % n)
	quit(0 if n > 0 else 1)
