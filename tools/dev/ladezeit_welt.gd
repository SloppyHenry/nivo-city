extends SceneTree
## Misst den Aufbau der ganzen Welt (world.tscn), Konsole ohne Bild.


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var scene := load("res://src/world/world.tscn") as PackedScene
	print("Szene laden: %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	var w := scene.instantiate()
	print("instantiate: %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	root.add_child(w)
	print("add_child (_ready aller): %d ms" % (Time.get_ticks_msec() - t0))
	quit()
