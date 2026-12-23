extends Node
## Picture of test models with books, signs and paintings (`.tmp/shots/rooms.png`):
## every GLB in the folder given after `--`, side by side.

const OUT := "res://.tmp/shots/rooms.png"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	get_window().size = Vector2i(1920, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.MOON
	env.environment.ambient_light_energy = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	add_child(env)
	var x := _models(OS.get_cmdline_user_args()[0])
	for lamp_x: float in [x * 0.25, x * 0.75]:
		var lamp := OmniLight3D.new()
		lamp.light_color = NeonPalette.LAMP_WARM
		lamp.light_energy = 2.4
		lamp.omni_range = 9.0
		lamp.position = Vector3(lamp_x, 2.8, 2.6)
		add_child(lamp)
	var cam := Camera3D.new()
	cam.position = Vector3(x * 0.5, 1.5, x * 0.62)
	cam.fov = 48.0
	add_child(cam)
	cam.make_current()
	for i: int in 40:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT)
	get_tree().quit()


func _models(folder: String) -> float:
	var x := 0.0
	for file: String in ResourceLoader.list_directory(folder):
		if not file.ends_with(".glb"):
			continue
		var node := (load(folder.path_join(file)) as PackedScene).instantiate() as Node3D
		add_child(node)
		var box := AABB()
		for part: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := part as MeshInstance3D
			box = box.merge(mesh.transform * mesh.get_aabb())
		node.rotation.y = PI
		node.position.x = x + box.size.x * 0.5
		x += box.size.x + 0.25
	return x
