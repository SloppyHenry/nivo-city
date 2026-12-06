extends SceneTree


## Warm start in the window: first frame, from when cars drive, when all citizens are there.
func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var w := (load("res://src/world/world.tscn") as PackedScene).instantiate()
	root.add_child(w)
	var life := w.get_node("PixelViewport/SubViewport/Scene3D/CityLife")
	await RenderingServer.frame_post_draw
	var first := Time.get_ticks_msec() - t0
	print("erstes Bild %d ms" % first)
	var cars_at := -1
	var people_at := -1
	var worst := 0
	var last := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await process_frame
		var now := Time.get_ticks_msec()
		worst = maxi(worst, now - last)
		last = now
		var v := life.get_node_or_null("Vehicles")
		var c := life.get_node_or_null("Citizens")
		if cars_at < 0 and v != null and v.get_child_count() > 0:
			cars_at = now - t0
		if people_at < 0 and c != null and c.get_child_count() >= 150:
			people_at = now - t0
		if cars_at >= 0 and people_at >= 0:
			break
	print(
		(
			"Autos ab %d ms, Leute komplett %d ms, längster Frame danach %d ms"
			% [cars_at, people_at, worst]
		)
	)
	quit()
