extends SceneTree
## Bridges and tunnels on the dedicated server (Paket 2, Punkt 3): builds the city of the map
## like the server ([ServerCity]) and checks what it computes for its guests: stored street
## heights, no junction under the overpass, road heights on the bridge, below it and in the
## tunnel, and the cars it simulates there.
##   godot --headless --path . --script tools/dev/abnahme/p2_server.gd -- <map folder>
## Output "P2S ok|FEHLER …", last line "P2S ERGEBNIS n/m". Untyped (--script).


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	var dir: String = OS.get_cmdline_user_args()[0]
	var body: RefCounted = load("res://tools/dev/abnahme/p2_server_run.gd").new()
	var code: int = await body.call("run", self, dir)
	quit(code)
