extends SceneTree
## Messung zu G2: Ladezeit (Neues Spiel bis Freigabe), Wechsel in den Modus „Zu Fuß“ und
## Bildzeiten beim Gehen (3 s Anlauf, 20 s Messung, Kreisbahn um den Startpunkt).
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/abnahme/g2_messung.gd [-- frei]
## "frei": ohne VSync und Bildraten-Deckel (Schalter aus `frame_schalter.gd`).
## Ausgabe: Zeilen "G2 …". Dynamisch typisiert wie die übrigen Fensterwerkzeuge.

const WARMUP_MS := 3000
const WALK_MS := 20000
const Switches := preload("res://tools/dev/messung/frame_schalter.gd")

var _phase := "start"
var _t0 := 0
var _phase_t := 0
var _last := 0
var _frames: Array[float] = []


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var ms := float(now - _last) / 1000.0
	_last = now
	match _phase:
		"start":
			_start()
		"laden":
			var screen := WorldLoadScreen.current
			if screen != null and screen.fraction >= 1.0:
				print("G2 geladen nach %d ms" % (Time.get_ticks_msec() - _t0))
				_next("warten")
		"warten":
			if Time.get_ticks_msec() - _phase_t > 4000:
				_walk()
				_next("anlauf")
		"anlauf":
			if Time.get_ticks_msec() - _phase_t > WARMUP_MS:
				_next("gehen")
		"gehen":
			_frames.append(ms)
			if Time.get_ticks_msec() - _phase_t > WALK_MS:
				_report()
				return true
	return false


func _next(phase: String) -> void:
	_phase = phase
	_phase_t = Time.get_ticks_msec()


func _start() -> void:
	AudioServer.set_bus_mute(0, true)
	GameContext.reset()
	GameContext.play_only = true
	_t0 = Time.get_ticks_msec()
	root.get_node("SceneRouter").call("go_to", "res://src/build/build_world.tscn")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	_next("laden")


## Zu Fuß gehen: Vorwärts und eine leichte Drehung halten.
func _walk() -> void:
	Switches.apply()
	DisplayServer.window_move_to_foreground()
	var modes := current_scene.get_node("PlayerModeSwitch")
	var t := Time.get_ticks_usec()
	modes.call(&"_enter", 1)
	print("G2 Figur erzeugt in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	Input.action_press(&"move_forward")
	Input.action_press(&"look_right", 0.45)
	_variant(modes.get("avatar").get("body"))


## Teilkosten: "ohne" blendet die Figur aus, "starr" hält die Animation an.
func _variant(body: Node3D) -> void:
	var args := OS.get_cmdline_user_args()
	if "ohne" in args:
		body.visible = false
		body.process_mode = Node.PROCESS_MODE_DISABLED
	if "starr" in args:
		body.process_mode = Node.PROCESS_MODE_DISABLED
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	var surfaces := 0
	for m: MeshInstance3D in meshes:
		surfaces += m.mesh.get_surface_count()
	print("G2 Figur: %d Meshes, %d Flächen" % [meshes.size(), surfaces])


func _report() -> void:
	var sorted := _frames.duplicate()
	sorted.sort()
	var sum := 0.0
	var over := 0
	for f: float in sorted:
		sum += f
		over += int(f > 20.0)
	var tail := maxi(1, sorted.size() / 100)
	var worst := 0.0
	for i: int in tail:
		worst += sorted[sorted.size() - 1 - i]
	var mean := sum / sorted.size()
	print(
		(
			"G2 gehen n=%d mittel=%.2f ms (%.1f fps) p99=%.2f max=%.2f ueber20=%d low1=%.1f fps"
			% [
				sorted.size(),
				mean,
				1000.0 / mean,
				sorted[sorted.size() - 1 - tail],
				sorted[sorted.size() - 1],
				over,
				1000.0 / (worst / tail)
			]
		)
	)
	var calls := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	print("G2 Draw Calls %d" % calls)
	print("G2 Fenster im Vordergrund: %s" % DisplayServer.window_is_focused())
