extends SceneTree
## Street heights in a window: one height for the next point, ramps up to a bridge and down
## into a tunnel with a few clicks, and the preview stays visible after building below
## ground and going back to ground level. Test map of the bridge run ([P2Map]).
##   godot --path . --script tools/dev/abnahme/strassenbau_hoehe.gd
## Output "SH ok|FEHLER <Name>", last line "SH ERGEBNIS n/m"; pictures into .tmp/shots/.

const LIB := "user://karten_sh_test"


func _initialize() -> void:
	var lib: Variant = load("res://src/build/maps/map_library.gd")
	lib.set("root", LIB)
	var make: Variant = load("res://tools/dev/abnahme/p2_map.gd")
	var dir: String = make.call("create")
	var src: Variant = load("res://src/world/maps/map_source.gd")
	src.set("active_dir", dir)
	src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_go()


func _go() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/strassenbau_hoehe_run.gd").new()
	var code: int = await runner.call("run", self)
	quit(code)
