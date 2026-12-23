extends SceneTree
## Renders the pictures of goods that have their own model ([ItemThumb], [constant MODELS]).
## Needs a window (not headless):
##   godot --path . -s res://tools/dev/bilder/item_thumbs.gd
## Existing images stay, except with `-- --neu`.

const OUT := "res://assets/textures/item_thumbs/%s.png"
const SIZE := 96
## Rendered larger and scaled down for smooth edges.
const SHOT := 384
## Ware → model.
const MODELS: Dictionary = {
	"bier": "res://assets/models/innen/nachtleben/hand_bierglas.glb",
	"cocktail": "res://assets/models/innen/nachtleben/hand_cocktail.glb",
}

var _view: SubViewport
var _cam: Camera3D
var _started := false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_setup()
		_run()
	return false


func _setup() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(SHOT, SHOT)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.near = 0.01
	_view.add_child(_cam)


func _run() -> void:
	var fresh := OS.get_cmdline_user_args().has("--neu")
	var made := 0
	for id: String in MODELS:
		if fresh or not FileAccess.file_exists(OUT % id):
			await _shoot(id)
			made += 1
	print("Warenbilder: %d neu, %d Modelle" % [made, MODELS.size()])
	quit()


func _shoot(id: String) -> void:
	var model := (load(MODELS[id]) as PackedScene).instantiate() as Node3D
	_view.add_child(model)
	var box := AABB()
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := n as MeshInstance3D
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var center := box.get_center()
	_cam.position = center + Vector3(0.45, 0.45, 1.0).normalized() * box.size.length() * 1.85
	_cam.look_at(center)
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _view.get_texture().get_image()
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	img.save_png(OUT % id)
	model.free()
