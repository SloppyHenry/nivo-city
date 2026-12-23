extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]nacht_bildrate.gd[/code].

const SETTLE := 3.5
const SAMPLES := 150
## Place: door x, z and turn (degrees) of the house; the camera stands across the street.
const PLACES := {
	"kneipe_altstadt": [-250.9, -205.8, 7.7],
	"kneipe_altstadt_2": [-374.9, 135.8, 89.8],
	"irish_pub": [-236.2, -175.9, -90.0],
	"brauhaus": [-244.7, -30.7, -90.0],
	"kneipe_ecke": [-190.4, -323.0, -90.0],
	"livemusik": [138.9, 238.9, 0.0],
	"rooftop_bar": [-72.3, -385.0, 90.0],
	"shisha_lounge": [159.8, 446.0, -90.0],
	"billardkneipe": [285.0, 148.7, 0.0],
	"grossraumdisco": [381.7, -296.9, 84.2],
	"techno_club": [425.6, -238.5, -90.1],
	"strandbar": [-150.0, -466.0, 0.0],
	"partyschiff": [-132.0, -490.0, 180.0],
}

var _client: GameClient


func measure() -> void:
	if not await _world_ready():
		print("RATE FEHLER: Welt nicht bereit")
		return
	_cam.fov = 60.0
	get_tree().current_scene.get_node("PixelViewport/SubViewport/Scene3D").add_child(_cam)
	var clock := _host.server_core().clock
	clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	for label: String in PLACES:
		clock.seconds = LATE
		var p: Array = PLACES[label]
		var turn := Basis(Vector3.UP, deg_to_rad(p[2]))
		var xf := Transform3D(turn, Vector3(p[0], 0.0, p[1]))
		_client.jump_next = true
		var feet := xf * Vector3(0.0, 0.0, -14.0)
		_modes.avatar.place(Vector2(feet.x, feet.z), deg_to_rad(p[2]))
		_look(xf * Vector3(6.0, 4.0, -19.0), xf * Vector3(0.0, 2.2, 0.0))
		await _wait(SETTLE)
		await _sample(label)
	print("RATE fertig")


## Like [method _boot], but also on a map without a single pub.
func _world_ready() -> bool:
	for i: int in 20000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_host = w.get_node_or_null("GameHost") as GameHost
		_client = w.get_node_or_null("GameClient") as GameClient
		if _modes == null or _host == null or _client == null or not _client.state.welcomed:
			continue
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		return true
	return false


func _sample(label: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for i: int in SAMPLES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var draws := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var prims := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	var mid := times[SAMPLES / 2]
	var late := times[int(SAMPLES * 0.95)]
	print("RATE %s %.1f %.1f %d %d %s" % [label, mid, late, draws, prims, _load()])


## Load of the machine (1 min); above 12 a time does not count.
func _load() -> String:
	var out := []
	OS.execute("uptime", [], out)
	return str(out[0]).get_slice("averages: ", 1).get_slice(" ", 0) if not out.is_empty() else "?"
