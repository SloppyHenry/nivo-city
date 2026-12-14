extends Node3D
## Scene of [code]gesture_shot.gd[/code] (loaded at runtime, after the autoloads).

var _frame := 0
var _bodies: Array = []


func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(3.2, 1.4, 2.6)
	add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.9, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.8, 0.85)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.5
	add_child(env)
	var x := -1.8
	for smooth: bool in [false, true]:
		for pose: int in [CitizenBody.TALK, CitizenBody.EAT]:
			var p := CitizenProfile.new()
			var b := CitizenBody.new()
			add_child(b)
			b.setup(p)
			if b._v2 != null:
				b._v2.visible = smooth
			for n: Node3D in [b.upper, b.leg_left, b.leg_right, b.arm_left, b.arm_right]:
				n.visible = not smooth
			b.position = Vector3(x, 0, 0)
			b.rotation.y = 0.9
			x += 1.2
			_bodies.append([b, pose])


func _process(delta: float) -> void:
	_frame += 1
	for e: Array in _bodies:
		var b: CitizenBody = e[0]
		b.animate(delta, 0.0, false)
		b.pose_at(delta, e[1])
	if _frame in [60, 100, 140]:
		DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
		get_viewport().get_texture().get_image().save_png("res://.tmp/shots/gesten_%d.png" % _frame)
	if _frame > 140:
		get_tree().quit()
