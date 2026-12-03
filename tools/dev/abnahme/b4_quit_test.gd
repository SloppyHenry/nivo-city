extends SceneTree
## B4: Beenden mitten im Füllen (Worker-Aufgaben offen). Start:
##   godot --headless --path . --script tools/dev/abnahme/b4_quit_test.gd
## Der Aufrufer prüft den Exit-Code (10 Läufe in Folge).


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	var bm: Node = current_scene.get_node("BuildMode")
	var h: Object = bm.get("houses")
	while not bm.get("roads").store.is_ready():
		await process_frame
	h.blocks.poll(true)
	for b: Object in h.blocks.blocks:
		if not b.outer and b.island.is_empty() and b.area > 3000.0:
			h.actions.fill_block_async(b, HouseCatalog.keys_of(""), 3)
			h.actions.fill_block_async(b, HouseCatalog.keys_of(""), 4)
			break
	h.actions.band_cache.request(h.actions.editor.plan, 99)
	await process_frame
	print("B4 QUIT busy=%s" % h.actions.is_busy())
	quit()
