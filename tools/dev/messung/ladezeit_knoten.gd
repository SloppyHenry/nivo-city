extends SceneTree
## Ladezeit je Knoten der Welt (_ready-Reihenfolge), Lücken über 50 ms.

var _last := 0


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var w := (load("res://src/world/world.tscn") as PackedScene).instantiate()
	_last = Time.get_ticks_msec()
	print("Szene: %d ms" % (_last - t0))
	_hook(w)
	root.add_child(w)
	print("Gesamt: %d ms" % (Time.get_ticks_msec() - t0))
	quit()


func _hook(n: Node) -> void:
	n.ready.connect(_on_ready.bind(n))
	for c: Node in n.get_children():
		_hook(c)


func _on_ready(n: Node) -> void:
	var now := Time.get_ticks_msec()
	if now - _last > 50:
		print("  %s +%d ms" % [n.name, now - _last])
	_last = now
