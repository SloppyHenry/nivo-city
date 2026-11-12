extends SceneTree
## Übernimmt ein Auto, fährt per Eingabe und speichert Screenshots.
var _f: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_d: float) -> bool:
	_f += 1
	var drive: Node = (
		current_scene.get_node_or_null("DriveController") if current_scene != null else null
	)
	if _f == 60:
		drive._take_center()
		print("DRIVING ", drive.car != null)
		if drive.car == null:
			var city: Node = current_scene.find_child("City", true, false)
			var v: Node = city.vehicles.vehicles[0]
			drive._start(v)
	if _f == 70:
		Input.action_press("car_forward")
	if _f == 200:
		Input.action_press("car_right")
	if _f == 230:
		Input.action_release("car_right")
		print("POS ", drive.car.position, " speed ", drive.car.physics.speed)
		root.get_texture().get_image().save_png(".gyro_tmp/shots/drive1.png")
		return true
	return false
