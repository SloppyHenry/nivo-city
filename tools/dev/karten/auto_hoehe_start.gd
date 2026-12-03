extends SceneTree
## Startet [code]tools/dev/karten/auto_hoehe.gd[/code]; erst zur Laufzeit geladen, damit die
## Autoloads beim Übersetzen schon da sind.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var script := load("res://tools/dev/karten/auto_hoehe.gd") as GDScript
	root.add_child(script.new() as Node)
