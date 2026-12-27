@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## Real single player game: the figure is moved 60 m without the server knowing and has to be
## back at the server's spot within three seconds. Window, own HOME:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/spieler/solo_recall_run.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveLauncher.begin("")
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame
	await create_timer(4.0).timeout
	var modes: PlayerModeSwitch = current_scene.get_node("PlayerModeSwitch")
	var before: Vector2 = modes.spot()
	print("RECALL mode %d at %s" % [modes.mode, before])
	modes.avatar.position += Vector3(0.0, 0.0, 60.0)
	await create_timer(0.3).timeout
	print("RECALL moved %.1f m" % modes.spot().distance_to(before))
	await create_timer(3.0).timeout
	var off: float = modes.spot().distance_to(before)
	print("RECALL %s, %.1f m from the old spot" % ["ok" if off < 3.0 else "FAILED", off])
	root.get_node(^"SceneRouter").call(&"quit_clean")
