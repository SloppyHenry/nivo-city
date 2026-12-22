extends Node
## Stage of [code]schnee_lauf.gd[/code]: waits for the world, holds the camera, saves pictures.

const OUT := "res://.tmp/schnee"

var _tag := "jetzt"
var _only: PackedStringArray = []
var _cam := Camera3D.new()
var _scene: Node3D = null
var _life: CityLife = null
var _view: SubViewport = null
var _modes: PlayerModeSwitch = null
var _weather: WeatherView = null


func _boot() -> bool:
	var t_end := Time.get_ticks_msec() + 300000
	while Time.get_ticks_msec() < t_end:
		await get_tree().create_timer(0.5).timeout
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or not w.has_node("PlayerModeSwitch"):
			continue
		_life = w.find_child("CityLife", true, false) as CityLife
		if _life == null or _life.vehicles == null or _life.vehicles.vehicles.size() < 20:
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_view = w.get_node("PixelViewport/SubViewport") as SubViewport
		_scene = _view.get_node("Scene3D") as Node3D
		_weather = get_tree().get_first_node_in_group(WeatherView.GROUP) as WeatherView
		(w.find_child("Hud", true, false) as CanvasLayer).visible = false
		_scene.add_child(_cam)
		_cam.fov = 70.0
		_cam.make_current()
		await _wait(8.0)
		return true
	return false


func _cover() -> float:
	return float(_weather.now["schneedecke"])


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/%s_%s.png" % [OUT, _tag, name]))
	print("SCHNEE Bild ", name)


func _aim(eye: Vector3, at: Vector3) -> void:
	_cam.make_current()
	_cam.global_position = eye
	_cam.look_at(at)


func _look(name: String, eye: Vector3, at: Vector3) -> void:
	_modes.put(Vector2(eye.x, eye.z) + Vector2(5.0, 0.0), 0.0, 1)
	_aim(eye, at)
	await _wait(6.0)
	_aim(eye, at)
	await _shot(name)
