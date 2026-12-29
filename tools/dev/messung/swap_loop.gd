@warning_ignore_start("untyped_declaration", "unsafe_method_access")
@warning_ignore_start("unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## Changes between figure and car over and over with sound running, to provoke the crash in the
## audio thread. Window, own HOME:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/swap_loop.gd \
##     <map folder or "nivo"> <rounds>
const MapPick := preload("res://tools/dev/messung/map_pick.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not MapPick.begin(args[1]):
		quit(1)
		return
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame
	print("SWAP driver %s, rounds %s" % [AudioServer.get_driver_name(), args[2]])
	var modes: Node = current_scene.get_node("PlayerModeSwitch")
	var drive: DriveController = current_scene.get_node("DriveController")
	var life := current_scene.find_child("CityLife", true, false) as CityLife
	for i: int in int(args[2]):
		modes.call("_remove_avatar")
		drive.start(life.vehicles.vehicles[i % life.vehicles.vehicles.size()])
		await _frames(5 + i % 25)
		var at := Vector2(drive.car.position.x, drive.car.position.z)
		drive.release(false)
		modes.call("_spawn_avatar", at, 0.0)
		await _frames(5 + i % 17)
		if i % 20 == 0:
			print("SWAP round %d" % i)
	print("SWAP done")
	root.get_node(^"SceneRouter").call(&"quit_clean")


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame
