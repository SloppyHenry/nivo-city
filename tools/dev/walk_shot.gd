extends SceneTree
## Moduswechsel-Test (E4 S3.4b): Vogel → Zu Fuß (laufen, rennen) → Auto → Zu Fuß → Vogel,
## je ein Bild nach .gyro_tmp/shots/e4_modus_*.png. Dynamisch typisiert (siehe drive_driver).

var _f: int = 0
var _modes: Node = null


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	root.push_input(ev)


func _shot(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png("res://.gyro_tmp/shots/e4_modus_%s.png" % name)
	print("MODUS ", name, " mode=", _modes.mode)


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 60:
		_modes = current_scene.get_node("PlayerModeSwitch")
		_press(&"toggle_walk")
	elif _f >= 61 and _f < 240:
		Input.action_press(&"car_forward")
		if _f > 150:
			Input.action_press(&"avatar_run")
	elif _f == 240:
		Input.action_release(&"car_forward")
		Input.action_release(&"avatar_run")
		_shot("fuss")
		_go_to_car()
	elif _f == 300:
		_shot("auto")
		_press(&"enter_car")
	elif _f == 360:
		_shot("ausgestiegen")
		_press(&"toggle_walk")
	elif _f == 420:
		_shot("vogel")
		return true
	return false


## Figur neben das erste KI-Auto stellen und einsteigen.
func _go_to_car() -> void:
	var v: Node3D = _modes._city.vehicles.vehicles[0]
	_modes.avatar.place(Vector2(v.position.x + 2.0, v.position.z), 0.0)
	_press(&"enter_car")
