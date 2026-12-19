extends SceneTree
## Guest of `p2_net.sh`: loads the map from the dedicated server (as joining does), starts it
## like the game and runs the bridge and tunnel checks of the p2 run on it (no building).
## Output like p2_bruecken_tunnel ("P2 …"), plus "P2G" lines for the download. Untyped.

const LIB := "user://p2_gast_karten"


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	var dir: String = await _download()
	if dir.is_empty():
		quit(1)
		return
	var src: Variant = load("res://src/world/maps/map_source.gd")
	src.set("active_dir", dir)
	src.call("reset")
	var t0 := Time.get_ticks_usec()
	change_scene_to_file("res://src/build/build_world.tscn")
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/p2_run.gd").new()
	runner.set("guest", true)
	var code: int = await runner.call("run", self, t0, dir, false)
	quit(code)


## The map from the server into an empty library; its folder or "".
func _download() -> String:
	var lib: Variant = load("res://src/build/maps/map_library.gd")
	lib.set("root", LIB)
	for e: Dictionary in lib.call("list"):
		lib.call("delete_map", str(e["id"]))
	var port := int(OS.get_cmdline_user_args()[1])
	var probe: Node = load("res://src/game/client/join_probe.gd").new()
	var got: Array[String] = []
	probe.connect("answered", func(_m: Dictionary, dir: String) -> void: got.append(dir))
	probe.connect("failed", func(t: String) -> void: got.append("FEHLER " + t))
	root.add_child(probe)
	var net: Variant = load("res://src/game/net/net_link.gd")
	probe.call("ask", net.call("dial", "ws://127.0.0.1:%d" % port, 0), "Gast", "p2")
	var t := 0
	while got.is_empty() and t < 3600:
		await process_frame
		t += 1
	probe.queue_free()
	var ok := not got.is_empty() and not got[0].begins_with("FEHLER")
	print("P2G %s Karte vom Server geladen %s" % ["ok" if ok else "FEHLER", str(got)])
	return got[0] if ok else ""
