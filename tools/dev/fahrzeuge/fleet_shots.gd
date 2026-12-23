extends SceneTree
## Window run for the whole fleet: every type as the traffic body (near), as the far body and
## as the full scene, in groups of similar size, then the driver's view of the traffic types.
## Screenshots to tools/dev/fahrzeuge/shots/ (not committed).
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/fahrzeuge/fleet_shots.gd

const OUT := "res://tools/dev/fahrzeuge/shots"
const PER_SHOT := 5
## Slope of the camera path and the free border around each row.
const VIEW := Vector3(0.75, 0.55, 1.0)

var _stage: Node3D
var _cam: Camera3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_stage = Node3D.new()
	root.add_child(_stage)
	_light()
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_cam.far = 2000.0
	_stage.add_child(_cam)
	_cam.make_current()
	_run.call_deferred()


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.light_energy = 1.2
	_stage.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08, 0.08, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	_stage.add_child(env)


func _run() -> void:
	var types: Array[StringName] = []
	types.append_array(VehicleTypes.AI_TRAFFIC)
	types.append(VehicleTypes.PLAYER)
	types.append_array(VehicleTypes.LATER)
	types.append_array(BusModels.TYPES)
	types.append_array(VehicleTypes.AIR)
	types.append_array(VehicleTypes.WATER)
	types.append_array(VehicleTypes.LOADS)
	types.sort_custom(func(a: StringName, b: StringName) -> bool: return _size(a) < _size(b))
	for from: int in range(0, types.size(), PER_SHOT):
		await _row(types.slice(from, from + PER_SHOT), from / PER_SHOT)
	await _drivers()
	quit(0)


func _size(typ: StringName) -> float:
	var m := VehicleModels.model(typ)
	return 0.0 if m == null else maxf(m.laenge_m, m.breite_m)


## One picture: per type the traffic body, behind it the far body and the full scene.
func _row(types: Array[StringName], index: int) -> void:
	var row := Node3D.new()
	_stage.add_child(row)
	var step := _size(types[-1]) * 1.25
	print("SHOT %d: %s" % [index, ", ".join(PackedStringArray(types))])
	for k: int in types.size():
		var m := VehicleModels.model(types[k])
		if m == null:
			continue
		var x := float(k) * step
		_traffic(row, m, Vector3(x, 0.0, 0.0))
		_mesh(row, m.body_far, Vector3(x, 0.0, -step))
		var full := Node3D.new()
		row.add_child(full)
		full.position = Vector3(x, 0.0, -step * 2.0)
		PlayerCarModel.new().build(full, NeonPalette.NEON_CYAN, types[k])
		for mi: MeshInstance3D in full.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 0.0
	var mid := Vector3(step * 2.0, 0.0, -step)
	_cam.look_at_from_position(mid + VIEW * step * 5.0, mid, Vector3.UP)
	await _shot("flotte_%02d" % index)
	row.queue_free()
	await process_frame


func _traffic(row: Node3D, m: VehicleModels.Model, at: Vector3) -> void:
	_mesh(row, m.body_near, at)
	if m.body_rear != null:
		var rear := _mesh(row, m.body_rear, at)
		rear.transform = rear.transform * BusModels.bent(Transform3D.IDENTITY, m.gelenk, 0.4)
	for i: int in m.rad_pos.size():
		var wheel := _mesh(row, m.wheel, at)
		var bend := 0.4 if m.body_rear != null else 0.0
		wheel.transform = wheel.transform * VehicleWheels.wheel_transform(m, i, 0.0, 0.3, bend)


func _mesh(row: Node3D, mesh: ArrayMesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.set_instance_shader_parameter(&"lack_farbe", VehicleParts.paint_of(NeonPalette.NEON_CYAN))
	row.add_child(mi)
	return mi


func _drivers() -> void:
	_cam.current = false
	var types: Array[StringName] = VehicleTypes.AI_TRAFFIC.duplicate()
	types.append(VehicleTypes.PLAYER)
	types.append_array(BusModels.TYPES)
	types.append_array([&"emg_ambulance", &"emg_police_patrol"] as Array[StringName])
	for typ: StringName in types:
		var car := PlayerCar.new()
		_stage.add_child(car)
		car.setup(Color(0.2, 0.5, 0.9), [] as Array[Rect2], 500.0, typ)
		car.place(Vector2(200.0, 0.0), 0.0)
		car.park()
		car.set_inside(true)
		car.camera.make_current()
		car.follow_camera(0.016)
		await _shot("fahrer_%s" % typ)
		car.queue_free()
		await process_frame


func _shot(name: String) -> void:
	for _i: int in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, name]))
	print("SHOT ", name)
