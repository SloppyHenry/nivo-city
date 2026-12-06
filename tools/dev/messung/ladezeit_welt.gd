extends SceneTree
## Measures the build-up of the whole world (world.tscn), console without image.


func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene := load("res://src/world/world.tscn") as PackedScene
	print("Szene laden: %d ms" % (Time.get_ticks_msec() - t0))
	var w := scene.instantiate()
	root.add_child(w)
	await process_frame
	print("Welt fertig nach (laden+_ready): %d ms" % (Time.get_ticks_msec() - t0))
	await process_frame
	await process_frame
	print("3 Frames: %d ms" % (Time.get_ticks_msec() - t0))
	quit()
