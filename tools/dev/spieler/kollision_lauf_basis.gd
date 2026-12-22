extends Node
## Start of the game, checks and pictures for [code]kollision_lauf_teil.gd[/code].

const SHOTS := "res://.tmp/shots/kollision/"

var _fails := 0
var _modes: PlayerModeSwitch
var _drive: DriveController
var _client: GameClient
var _life: CityLife


## Free way from [param at] to 1.6 m before [param goal].
func _sees(goal: Vector2, at: Vector2, y: float) -> bool:
	var end := goal + (at - goal).normalized() * 1.6
	return _life.solids.walk(at, end, y, PackedVector3Array()).distance_to(end) < 0.05


func _boot() -> bool:
	var t_end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < t_end:
		i += 1
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_client = w.get_node_or_null("GameClient") as GameClient
		_drive = w.get_node_or_null("DriveController") as DriveController
		_life = w.get_node_or_null("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife
		if _modes != null and _modes.avatar == null and _client != null and _client.state.welcomed:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		if _modes != null and _modes.avatar != null and _drive.own != null and _life != null:
			return true
	return false


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	if not ok:
		_fails += 1


## Picture from the side at [param p], with somebody coming along [param dir].
func _side_shot(label: String, p: Vector3, dir: Vector2) -> void:
	var before := _camera_now()
	var cam := Camera3D.new()
	_life.add_child(cam)
	var side := dir.orthogonal()
	var best := side
	for k: int in 16:
		var d := side.rotated(TAU * k / 16.0)
		var from := Vector2(p.x, p.z) + d * 6.5
		if (
			absf(d.dot(dir)) < 0.8
			and _life.solids.is_open(from, p.y)
			and _sees(Vector2(p.x, p.z), from, p.y)
		):
			best = d
			break
	cam.global_position = p + Vector3(best.x, 0.0, best.y) * 6.0 + Vector3.UP * 2.2
	cam.look_at(p + Vector3.UP * 0.9)
	cam.make_current()
	var lamp := OmniLight3D.new()
	lamp.light_color = NeonPalette.HEADLIGHT
	lamp.omni_range = 14.0
	lamp.light_energy = 3.0
	cam.add_child(lamp)
	for i: int in 4:
		await get_tree().process_frame
	await _shot(label)
	before.make_current()
	cam.queue_free()


func _camera_now() -> Camera3D:
	return _life.get_viewport().get_camera_3d()


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(SHOTS + label + ".png")
	get_tree().root.get_texture().get_image().save_png(path)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
