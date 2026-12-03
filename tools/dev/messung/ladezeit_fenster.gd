extends SceneTree
## Zeit bis zum ersten gezeichneten Bild der Welt im Fenster (nicht headless).
## Aufruf: godot --path . --script tools/dev/messung/ladezeit_fenster.gd


func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var w := (load("res://src/world/world.tscn") as PackedScene).instantiate()
	root.add_child(w)
	var ready_ms := Time.get_ticks_msec() - t0
	await RenderingServer.frame_post_draw
	print("Welt _ready: %d ms, erstes Bild: %d ms" % [ready_ms, Time.get_ticks_msec() - t0])
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 2500:
		await process_frame
	var life := w.get_node("PixelViewport/SubViewport/Scene3D/CityLife")
	var people: int = life.get_node("Citizens").get_child_count()
	var cars: int = life.get_node("Vehicles").get_child_count()
	print("nach 2,5 s: %d Leute, %d Fahrzeug-Knoten" % [people, cars])
	quit()
