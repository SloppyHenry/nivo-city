extends SceneTree
## Window run for the vehicle package: every AI type with its wheels (drawn by
## [VehicleWheels.wheel_transform] like in traffic, rolled and steered) from the side,
## then the driver's view of two player cars. Screenshots to tools/dev/fahrzeuge/shots/ (not committed).
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/fahrzeuge/vehicle_shots.gd

const OUT := "res://tools/dev/fahrzeuge/shots"
const TYPES_PER_ROW := 5
const GAP := Vector2(7.0, 9.0)

var _stage: Node3D
var _cam: Camera3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_stage = Node3D.new()
	root.add_child(_stage)
	_light()
	_cam = Camera3D.new()
	_stage.add_child(_cam)
	_cam.make_current()
	_run.call_deferred()


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.light_energy = 1.4
	_stage.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08, 0.08, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	_stage.add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	floor.mesh = plane
	_stage.add_child(floor)


func _run() -> void:
	var types: Array[StringName] = []
	types.append_array(VehicleTypes.AI_TRAFFIC)
	types.append_array(BusModels.TYPES)
	var wheels: Array[Dictionary] = []
	for k: int in types.size():
		var m := VehicleModels.model(types[k])
		if m == null:
			continue
		var at := Vector3(
			float(k % TYPES_PER_ROW) * GAP.x * 2.0, 0.0, float(k / TYPES_PER_ROW) * GAP.y * 2.0
		)
		if BusModels.is_bus(types[k]):
			at.x += float(k % TYPES_PER_ROW) * 6.0
		var body := MeshInstance3D.new()
		body.mesh = m.body_near
		# Side on: the car faces +x.
		body.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), at)
		_stage.add_child(body)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m.wheel
		mm.instance_count = m.rad_pos.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_stage.add_child(mmi)
		wheels.append({"m": m, "mm": mm, "xf": body.transform})
	for frame: int in 3:
		for w: Dictionary in wheels:
			var m: VehicleModels.Model = w["m"]
			for i: int in m.rad_pos.size():
				var t := VehicleWheels.wheel_transform(
					m, i, float(frame) * 1.1, 0.35 * float(frame - 1)
				)
				(w["mm"] as MultiMesh).set_instance_transform(i, (w["xf"] as Transform3D) * t)
		for row: int in ceili(float(types.size()) / TYPES_PER_ROW):
			var z := float(row) * GAP.y * 2.0
			_cam.fov = 60.0
			_cam.look_at_from_position(
				Vector3(36.0, 1.6, z - 26.0), Vector3(36.0, 0.8, z), Vector3.UP
			)
			await _shot("raeder_reihe%d_bild%d" % [row, frame])
	await _drivers()
	quit(0)


func _drivers() -> void:
	_cam.current = false
	for typ: StringName in [
		&"car_jdm_coupe", &"util_delivery_van", &"car_city_compact", &"car_offroad_4x4"
	]:
		var car := PlayerCar.new()
		_stage.add_child(car)
		car.setup(Color(0.2, 0.5, 0.9), [] as Array[Rect2], 500.0, typ)
		car.place(Vector2(200.0, 0.0), 0.0)
		car.park()
		car.set_inside(true)
		car.camera.make_current()
		car.follow_camera(0.016)
		await _shot("innen_%s" % typ)
		car.look = Vector2(1.0, 0.0)
		car.follow_camera(0.016)
		await _shot("innen_%s_links" % typ)
		car.queue_free()
		await process_frame


func _shot(name: String) -> void:
	for _i: int in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, name]))
	print("SHOT ", name)
