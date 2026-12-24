extends Node
## What the runs through the night life share: boot, figure, camera, pictures, frame time.

const SHOTS := "res://.tmp/shots/nacht/"
## Second of the clock at which it is half past eleven.
const LATE := 150.0
const FRAMES := 60

var _fails := 0
var _modes: PlayerModeSwitch
var _use: NightUse
var _cam := Camera3D.new()
var _host: GameHost


func _free(art: String) -> Array:
	for v: NightVenues.Venue in _use.venues.list:
		var busy := {}
		var guests := _use.life.people(v)
		for k: int in range(0, guests.size(), 4):
			busy[int(guests[k])] = true
		for i: int in v.stands.size():
			if v.stands[i]["art"] == art and v.stands[i]["innen"] and not busy.has(i):
				return [v, i]
	return []


func _put(at: Vector3, v: NightVenues.Venue) -> void:
	_use.client.jump_next = true
	_modes.avatar.position.y = at.y
	_modes.avatar.place(Vector2(at.x, at.z), v.xf.basis.get_euler().y)


func _key() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)


## Frame time with the people and, right after, without them.
func _measure(label: String) -> void:
	var full := await _frame_ms()
	var count := _use.life.figure_count()
	_use.life.process_mode = Node.PROCESS_MODE_DISABLED
	for f: Node in _use.life.get_children():
		if f is NightFigure:
			(f as Node3D).visible = false
	var empty := await _frame_ms()
	for f: Node in _use.life.get_children():
		if f is NightFigure:
			(f as Node3D).visible = true
	_use.life.process_mode = Node.PROCESS_MODE_INHERIT
	print("  %-32s Figuren %2d, %.1f ms je Bild, ohne %.1f" % [label, count, full, empty])


func _frame_ms() -> float:
	var t := Time.get_ticks_usec()
	for i: int in FRAMES:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - t) / 1000.0 / FRAMES


func _look(from: Vector3, to: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(to)
	_cam.make_current()


func _boot() -> bool:
	var end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < end:
		i += 1
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_use = w.get_node_or_null("NachtNutzen") as NightUse
		_host = w.get_node_or_null("GameHost") as GameHost
		if _modes == null or _use == null or not _use.client.state.welcomed:
			continue
		for n: Node in w.find_children("*", "", true, false):
			if n is FriesGame3D:  # its stand appears in front of the figure
				n.process_mode = Node.PROCESS_MODE_DISABLED
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		return true
	return false


func _hud(on: bool) -> void:
	(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = on


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	_fails += int(not ok)


func _shot(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
