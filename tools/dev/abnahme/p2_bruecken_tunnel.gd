extends SceneTree
## Bridges and tunnels in a window (Paket 2): own test map (flat land at 12 m, a river, a
## mountain), builds a street over the river, an overpass over another street (start and end
## raised, forced bridge, no junction) and a street through the mountain (tunnel with two
## portals), drives the player car through and over everything, toggles the underground
## view, saves and reloads. Pictures into .tmp/shots/.
##   godot --path . --script tools/dev/abnahme/p2_bruecken_tunnel.gd
##   SteamDeck=1 godot --path . --script tools/dev/abnahme/p2_bruecken_tunnel.gd -- deck
## Output "P2 ok|FEHLER <Name>", "P2 MESSUNG …", last line "P2 ERGEBNIS n/m". Untyped: the
## run (`p2_run.gd`) is loaded only once the world stands.

const LIB := "user://karten_p2_test"


func _initialize() -> void:
	var deck := OS.get_cmdline_user_args().has("deck")
	if deck:
		DisplayServer.window_set_size(Vector2i(1280, 800))
	var lib: Variant = load("res://src/build/maps/map_library.gd")
	lib.set("root", LIB)
	var make: Variant = load("res://tools/dev/abnahme/p2_map.gd")
	var dir: String = make.call("create")
	var src: Variant = load("res://src/world/maps/map_source.gd")
	src.set("active_dir", dir)
	src.call("reset")
	var t0 := Time.get_ticks_usec()
	change_scene_to_file("res://src/build/build_world.tscn")
	_go(t0, dir, deck)


func _go(t0: int, dir: String, deck: bool) -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/p2_run.gd").new()
	var code: int = await runner.call("run", self, t0, dir, deck)
	quit(code)
