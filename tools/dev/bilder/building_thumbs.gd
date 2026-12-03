extends SceneTree
## Rendert je Katalog-Modell ([BuildingCatalog]) ein Vorschaubild nach
## [constant OUT_DIR] (`gruppe__modell.png`). Braucht ein Fenster (nicht headless):
##   godot --path . -s res://tools/dev/bilder/building_thumbs.gd
## Vorhandene Bilder bleiben, außer mit `-- --neu`.

const OUT_DIR := "res://assets/textures/building_thumbs/"
const SIZE := 96

var _view: SubViewport
var _cam: Camera3D
var _holder: Node3D


## Pfad des Vorschaubilds zu [key].
static func thumb_path(key: String) -> String:
	return OUT_DIR + key.replace("/", "__") + ".png"


func _initialize() -> void:
	_setup()
	_run.call_deferred()


func _setup() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(SIZE, SIZE)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.MOON
	env.environment.ambient_light_energy = 0.6
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_view.add_child(_cam)
	_holder = Node3D.new()
	_view.add_child(_holder)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var fresh := OS.get_cmdline_user_args().has("--neu")
	var made := 0
	var keys: Array[String] = []
	for tab: String in BuildingCatalog.tabs():
		for key: String in BuildingCatalog.tabs()[tab]:
			if not keys.has(key):
				keys.append(key)
	for key: String in keys:
		if not fresh and FileAccess.file_exists(thumb_path(key)):
			continue
		await _shoot(key)
		made += 1
	print("Vorschaubilder: %d neu, %d Modelle" % [made, keys.size()])
	quit()


func _shoot(key: String) -> void:
	for c: Node in _holder.get_children():
		c.free()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BuildingAssets.near_mesh(key)
	_holder.add_child(mesh)
	var box := mesh.mesh.get_aabb()
	var center := box.get_center()
	var dist := box.size.length() * 1.9
	_cam.position = center + Vector3(0.75, 0.6, 1.0).normalized() * dist
	_cam.look_at(center)
	_cam.far = dist * 4.0
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_png(thumb_path(key))
