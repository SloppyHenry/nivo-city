extends SceneTree
## Starts [code]tools/dev/karten/auto_hoehe.gd[/code]; only loaded at runtime so the
## autoloads are already there at compile time.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var script := load("res://tools/dev/karten/auto_hoehe.gd") as GDScript
	root.add_child(script.new() as Node)
