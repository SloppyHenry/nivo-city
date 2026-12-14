extends SceneTree
## Every in-game UI next to the HUD for a style check: HUD, inventory (I), orders (J), big map
## (M), pause menu (ESC), settings (O) and the map editor.
##   godot --path . --resolution 1280x720 --script tools/dev/bilder/ui_abgleich_shot.gd
## Images: user://ui_abgleich/*.png. End: "UI SHOT fertig".

const SHOTS := "user://ui_abgleich/"

var _world: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	for i: int in 6000:
		await process_frame
		var w := current_scene
		if w != null and w.has_node("GameClient") and w.get_node("GameClient").state.welcomed:
			_world = w
			break
	if _world == null:
		print("UI SHOT FEHLER")
		quit(1)
		return
	await _wait(2.0)
	await _shot("0_hud")
	for pair: Array in [["1_inventar", KEY_I], ["2_auftraege", KEY_J], ["3_karte", KEY_M]]:
		await _keys([pair[1]])
		await _wait(0.6)
		await _shot(pair[0])
		await _keys([pair[1]])
		await _wait(0.3)
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var pause: Control = load("res://src/game/pause_menu.gd").new()
	layer.add_child(pause)
	await _wait(0.8)
	await _shot("4_pause")
	pause.queue_free()
	await _wait(0.3)
	var settings: Node = load("res://src/ui/settings_menu/settings_menu.tscn").instantiate()
	layer.add_child(settings)
	await _wait(1.0)
	await _shot("5_einstellungen")
	settings.queue_free()
	await _wait(0.3)
	var build := _by_class(root, &"BuildMode")
	if build != null:
		build.call(&"enter_build")
		await _wait(2.0)
		await _shot("6_editor")
	print("UI SHOT fertig")
	quit()


func _keys(codes: Array) -> void:
	for code: Variant in codes:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = true
		Input.parse_input_event(key)
		await process_frame
		key = key.duplicate()
		key.pressed = false
		Input.parse_input_event(key)
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(SHOTS + name + ".png")
	print("BILD ", name)


func _by_class(from: Node, name: StringName) -> Node:
	for n: Node in from.find_children("*", "", true, false):
		var script: Script = n.get_script()
		if script != null and script.get_global_name() == name:
			return n
	return null
