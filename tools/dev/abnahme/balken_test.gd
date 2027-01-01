extends SceneTree
var _args := {}
var _cam := Camera3D.new()
var _view: SubViewport


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	Engine.set_meta(&"weather_forced", "klar")
	var src: Variant = load("res://src/world/maps/map_source.gd")
	src.set("active_dir", ProjectSettings.globalize_path(_args["karte"]))
	src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _w(n: int) -> void:
	for i: int in n:
		await process_frame


func _pic(n: String) -> void:
	await _w(8)
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_jpg("res://.tmp/shots/schwimmstil/balken/%s.jpg" % n, 0.95)


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	var build: Node = current_scene.get_node("BuildMode")
	while not build.get("roads").store.is_ready():
		await process_frame
	await _w(60)
	build.get("visuals").overlay.visible = false
	_view = current_scene.get_node("PixelViewport/SubViewport")
	_cam.far = 3000.0
	_cam.fov = 50.0
	_view.get_node("Scene3D").add_child(_cam)
	build.call("enter_play")
	await _w(200)
	root.find_child("PlayerModeSwitch", true, false).call("put", Vector2(60, -505), 0.0, 1)
	await _w(150)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://.tmp/shots/schwimmstil/balken")
	)
	_cam.look_at_from_position(Vector3(80, 2.2, -497), Vector3(95, -0.4, -510))
	_cam.make_current()
	await _w(60)
	await _pic("000")
	var hits: Array[VisualInstance3D] = []
	var box := AABB(Vector3(88, -1.6, -516), Vector3(7, 1.8, 8))
	for n: Node in root.find_children("*", "VisualInstance3D", true, false):
		var v := n as VisualInstance3D
		if v is Light3D or not v.is_visible_in_tree():
			continue
		if (v.global_transform * v.get_aabb()).intersects(box):
			hits.append(v)
	var i := 1
	for v: VisualInstance3D in hits:
		print(
			(
				"STIL %03d %s %s %s"
				% [i, v.get_path(), v.global_transform * v.get_aabb(), v.get_class()]
			)
		)
		if i < 45:
			v.visible = false
			await _pic("%03d" % i)
			v.visible = true
		i += 1
	RenderingServer.global_shader_parameter_set(&"wave_info", Vector4.ZERO)
	await _pic("900")
	_cam.position += Vector3(-6, 0, 0)
	await _pic("901")
	_cam.position += Vector3(0, 3, 0)
	await _pic("902")
	print("STIL FERTIG")
	quit()
