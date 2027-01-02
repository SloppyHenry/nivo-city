extends "res://tools/dev/licht/auto_ampel.gd"
## What the light of the cars ([CarLight]) and the relief of the carriageway ([RoadRelief]) cost,
## in turns at the light ([code]auto_licht.gd -- --kosten[/code]).

const ROUNDS := 8
## Frames of one look in one round, and those left out after the change.
const COUNTED := 60
const SETTLE := 15


func start(args: PackedStringArray = []) -> void:
	# A covered window is not drawn, its times would mean nothing.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await super(args)


func _shoot(sky: String) -> void:
	_look(_spots()["seite"])
	await _wait(4.0)
	await _no_flash()
	get_tree().paused = true
	for node: Node in _life.find_children("*", "VehicleLights", true, false):
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	StreetLight.use(true, get_tree())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for view: String in _spots():
		_look(_spots()[view])
		await _wait(2.0)
		await _rounds("%s_%s" % [view, sky])
	_wear("neu")
	_script_time()
	_wear("jetzt")
	get_tree().paused = false


func _wear(look: String) -> void:
	CarLight.use(look != "jetzt", get_tree())
	RoadRelief.use(look == "neu_fahrbahn")


## Time of the script behind the light, in parts (ms per frame).
func _script_time() -> void:
	var light := _life.find_children("*", "CarLight", true, false)[0] as CarLight
	var eye := _cam.global_position
	var rows := light._traffic_rows()
	var parts: Dictionary[String, Callable] = {
		"Autos": light._traffic_rows,
		"Figuren": light._figures.bind(eye),
		"Figuren suchen": func() -> void: _look_again(light, eye),
		"Uebergabe": light._hand_over.bind(rows, eye),
	}
	for part: String in parts:
		var from := Time.get_ticks_usec()
		for i: int in 200:
			parts[part].call()
		print("GEHWEG MITTEL Skript %s: %.3f ms" % [part, (Time.get_ticks_usec() - from) / 2e5])


func _look_again(light: CarLight, eye: Vector3) -> void:
	light._next_look = -1.0
	light._look_around(eye)


func _rounds(label: String) -> void:
	var gpu: Dictionary[String, Array] = {}
	var frame: Dictionary[String, Array] = {}
	for turn: int in ROUNDS:
		for look: String in LOOKS:
			_wear(look)
			var took := await _times()
			gpu.get_or_add(look, []).append(took.x)
			frame.get_or_add(look, []).append(took.y)
	for look: String in LOOKS:
		var more: Array[float] = []
		for turn: int in ROUNDS:
			more.append(gpu[look][turn] - gpu["jetzt"][turn])
		more.sort()
		print(
			(
				"GEHWEG MITTEL %s %s: GPU %.2f ms, Bild %.2f ms, gegen jetzt %+.2f (Viertel %+.2f bis %+.2f)"
				% [label, look, _mid(gpu[look]), _mid(frame[look]), _mid(more), more[2], more[-3]]
			)
		)


## GPU and whole frame (ms).
func _times() -> Vector2:
	var port := _cam.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	for i: int in SETTLE:
		await RenderingServer.frame_post_draw
	var sum := 0.0
	var from := Time.get_ticks_usec()
	for i: int in COUNTED:
		await RenderingServer.frame_post_draw
		sum += RenderingServer.viewport_get_measured_render_time_gpu(port)
	if not DisplayServer.window_can_draw():
		print("GEHWEG: Fenster nicht gezeichnet, ungültig")
	return Vector2(sum, (Time.get_ticks_usec() - from) / 1000.0) / COUNTED


func _mid(values: Array) -> float:
	var row := values.duplicate()
	row.sort()
	return (row[row.size() / 2 - 1] + row[row.size() / 2]) * 0.5
