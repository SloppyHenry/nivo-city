extends SceneTree
## Renders every street furniture type with the real placement
## ([method StreetFurniture._placement], facing +X) from the street side and
## from behind to .tmp/shots/moebel_<typ>_<seite>.png. Needs a window:
## Loaded dynamically (autoloads).
##   godot --path . -s res://tools/dev/bilder/furniture_shot.gd

const SIZE := 480

var _view: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _sf: Variant = null


func _initialize() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(SIZE, SIZE)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.8)
	env.environment.ambient_light_energy = 0.8
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 60, 0)
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_view.add_child(_cam)
	_holder = Node3D.new()
	_view.add_child(_holder)
	_sf = load("res://src/world/props/street_furniture.gd")
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	for prop: String in _sf._glb_names():
		await _shoot(prop, "strasse", Vector3(1.0, 0.25, 0.35))
		await _shoot(prop, "hinten", Vector3(-1.0, 0.25, 0.35))
		await _shoot(prop, "nah", Vector3(1.0, 0.1, 0.2))
	quit()


func _shoot(prop: String, side: String, dir: Vector3) -> void:
	for c: Node in _holder.get_children():
		c.free()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _sf._mesh(prop)
	mesh.transform = _sf._placement(Vector3.ZERO, Vector3.RIGHT)
	_holder.add_child(mesh)
	var box := mesh.transform * mesh.mesh.get_aabb()
	var center := box.get_center()
	var dist := maxf(box.size.length(), 1.0) * 1.6
	if side == "nah":
		center = Vector3(center.x, box.end.y - 0.4, center.z)
		dist = 1.4
	_cam.position = center + dir.normalized() * dist
	_cam.look_at(center)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_png("res://.tmp/shots/moebel_%s_%s.png" % [prop, side])
