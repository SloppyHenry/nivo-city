extends SceneTree
## PC client for the companion end-to-end run (nivos/tools/e2e.sh): joins by invite code over
## iroh and starts / ends a shift when the trigger files appear.
##   godot --headless --path . -s res://tools/dev/abnahme/nivos_pc.gd -- <code> <konto> <name> <dir>
## The account token comes from NIVO_E2E_TOKEN. Output "PC …". Game classes are loaded at run time.

var _client: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[3]
	await process_frame
	var link: Object = load("res://src/game/net/iroh_game_link.gd").dial(args[0])
	if link == null:
		print("PC FEHLER kein Link")
		quit(1)
		return
	var client: Node = load("res://src/game/client/game_client.gd").new()
	client.setup(link, args[1], args[2])
	client.token = OS.get_environment("NIVO_E2E_TOKEN")
	client.rejected.connect(
		func(code: String, text: String) -> void: print("PC abgelehnt %s %s" % [code, text])
	)
	client.disconnected.connect(func(reason: String) -> void: print("PC getrennt %s" % reason))
	client.phone_shown.connect(
		func(id: String, look: Dictionary) -> void:
			print("PC Handy %s: %s" % [id, look.get("modell", "weg")])
	)
	root.add_child(client)
	_client = client
	if not await _until(func() -> bool: return client.state.welcomed, 240.0):
		print("PC FEHLER nicht beigetreten")
		quit(1)
		return
	print("PC beigetreten, Geld %d" % client.state.cash)
	# The route the app sets must arrive here too (same route in game and NivOS).
	var last_navi := [-1]
	client.state_changed.connect(
		func(s: ClientState) -> void:
			var m := int(s.navi.get("meter", 0)) if s.navi.has("punkte") else 0
			if m != last_navi[0]:
				last_navi[0] = m
				var goal: Dictionary = s.navi.get("ziel", {})
				var steps: Array = s.navi.get("schritte", [])
				if m == 0:
					print("PC Navi leer")
				else:
					print("PC Navi %s %d m, %d Schritte" % [goal.get("name", "?"), m, steps.size()])
	)
	for step: String in ["start", "ende"]:
		if not await _until(
			func() -> bool: return FileAccess.file_exists(dir.path_join(step)), 600.0
		):
			break
		client.request_shift("pommesbude")
		var wanted: bool = step == "start"
		await _until(func() -> bool: return client.state.life.has("schicht") == wanted, 20.0)
		print(
			(
				"PC Schicht %s: laeuft=%s Geld %d"
				% [step, client.state.life.has("schicht"), client.state.cash]
			)
		)
	await _until(func() -> bool: return FileAccess.file_exists(dir.path_join("fertig")), 120.0)
	client.leave()
	quit(0)


func _until(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		# Like the game: report the position, which also keeps the connection alive.
		if _client != null and _client.state.welcomed and not _client.state.spot.is_empty():
			var spot: Dictionary = _client.state.spot
			var pos := Vector2(float(spot["x"]), float(spot["z"]))
			_client.report_movement(pos, float(spot["yaw"]), int(spot["modus"]))
		await process_frame
	return false
