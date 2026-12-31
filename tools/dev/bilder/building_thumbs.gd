extends SceneTree
## Renders a preview image per catalog model ([BuildingCatalog]) to
## [constant OUT_DIR] (`gruppe__modell.png`). Needs a window (not headless):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/bilder/building_thumbs.gd
## Existing images stay, except with `-- --neu`. Images sit on the build-menu backdrop ([method backdrop]).
## `-- --app <folder>`: larger street-side images of every building of the property market
## (`einheiten.json`) for the phone app, written to <folder>.

const OUT_DIR := "res://assets/textures/building_thumbs/"
const SIZE := 96
const APP_SIZE := 320
## Models whose front does not face -Z: turn (degrees) that brings it there.
const TURNED := {"freizeit/bowlingcenter": 180.0}
const UNITS := "res://resources/interiors/einheiten.json"

var _view: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _app := ""


## Path of the preview image for [key].
static func thumb_path(key: String) -> String:
	return OUT_DIR + key.replace("/", "__") + ".png"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--app")
	if at >= 0 and at + 1 < args.size():
		_app = args[at + 1]
	_setup()
	_run.call_deferred()


func _setup() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(APP_SIZE, APP_SIZE) if not _app.is_empty() else Vector2i(SIZE, SIZE)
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
	sun.rotation_degrees = Vector3(-50, 215, 0)  # from the street side, as the camera
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_view.add_child(_cam)
	_holder = Node3D.new()
	_view.add_child(_holder)


func _run() -> void:
	if not _app.is_empty():
		await _run_app()
		return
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


func _run_app() -> void:
	DirAccess.make_dir_recursive_absolute(_app)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS))
	var keys: Array = (data as Dictionary).keys() if data is Dictionary else []
	for key: String in keys:
		await _shoot(key, _app.path_join(key.replace("/", "__") + ".png"), Vector3(0.8, 0.45, -1.0))
	print("Immobilien-Bilder: %d" % keys.size())
	quit()


func _shoot(key: String, path := "", from := Vector3(0.75, 0.6, -1.0)) -> void:
	for c: Node in _holder.get_children():
		c.free()
	var mesh := MeshInstance3D.new()
	mesh.mesh = (load("res://src/world/works/wind_turbine_parts.gd") as GDScript).call(
		&"whole", key
	)
	mesh.rotation_degrees.y = float(TURNED.get(key, 0.0))
	_holder.add_child(mesh)
	_shut_gates(key)
	var box := mesh.transform * mesh.mesh.get_aabb()
	var center := box.get_center()
	var dist := box.size.length() * 1.9
	_cam.position = center + from.normalized() * dist
	_cam.look_at(center)
	_cam.far = dist * 4.0
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := _view.get_texture().get_image()
	if path.is_empty():
		shot = backdrop(shot)
	shot.save_png(thumb_path(key) if path.is_empty() else path)


## The gates of [param key], which the near stage leaves to [StationGates].
func _shut_gates(key: String) -> void:
	var parts := StationGates._parts(key)
	for ending: String in StationCars.gate_names(key):
		if not parts.has(ending):
			continue
		var gate := MeshInstance3D.new()
		gate.mesh = parts[ending]["mesh"]
		gate.transform = parts[ending]["xf"]
		_holder.add_child(gate)


## Puts [param shot] (transparent background) on the editor backdrop: night sky fading into the
## violet horizon glow of the build menu, a dark street plate under the building.
static func backdrop(shot: Image) -> Image:
	shot.convert(Image.FORMAT_RGBA8)
	var w := shot.get_width()
	var h := shot.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var plate := int(h * 0.78)
	for y: int in h:
		var t := float(y) / float(h - 1)
		var sky := NeonPalette.NIGHT_SKY.lerp(NeonPalette.HORIZON_GLOW, pow(t, 1.6))
		var row := (
			sky if y < plate else NeonPalette.ASPHALT.lerp(NeonPalette.NIGHT_SKY, (t - 0.78) / 0.22)
		)
		for x: int in w:
			var edge := absf(float(x) / float(w - 1) - 0.5) * 2.0
			out.set_pixel(x, y, row.darkened(0.25 * edge * edge))
	out.blend_rect(shot, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return out
