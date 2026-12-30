extends SceneTree
## Renders a 96x96 3D preview image for every furniture model of homes, and for the catalog
## pieces kept in the folders of other buildings, to `assets/textures/furniture_thumbs/`.
##   godot --path . -s res://tools/dev/bilder/furniture_thumbs.gd

const SRC_DIRS: Array[String] = [
	"res://assets/models/innen/wohnungsmoebel/",
	"res://assets/models/innen/moebel/",
]
const CATALOG := "res://native/rust/src/leben/wohnungsmoebel_katalog.json"
const SHARED := "res://assets/models/innen/%s/%s.glb"
const OUT_DIR := "res://assets/textures/furniture_thumbs/"
const SIZE := 96
## Lamps glow at most this much in the small pictures, else their shape drowns in white.
const GLOW_MAX := 0.25

var _view: SubViewport
var _cam: Camera3D
var _holder: Node3D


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
	env.environment.ambient_light_energy = 0.95
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.glow_enabled = false
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 145, 0)
	sun.light_energy = 1.25
	_view.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, -35, 0)
	fill.light_energy = 0.4
	fill.light_color = NeonPalette.NEON_CYAN
	_view.add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = 32.0
	_view.add_child(_cam)
	_holder = Node3D.new()
	_view.add_child(_holder)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var fresh := OS.get_cmdline_user_args().has("--neu")
	var made := 0
	var seen := {}
	for path: String in _models():
		var id := path.get_file().get_basename()
		if seen.has(id):
			continue
		seen[id] = true
		if not fresh and FileAccess.file_exists(OUT_DIR + id + ".png"):
			continue
		await _shoot(path, id)
		made += 1
	print("Möbel-Vorschaubilder: %d neu (%d gesamt)" % [made, seen.size()])
	quit()


static func _models() -> PackedStringArray:
	var out := PackedStringArray()
	for src: String in SRC_DIRS:
		for f: String in DirAccess.get_files_at(src):
			if f.ends_with(".glb"):
				out.append(src + f)
	for m: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(CATALOG)):
		out.append(SHARED % [m["ordner"], m["id"]])
	return out


func _shoot(path: String, id: String) -> void:
	for c: Node in _holder.get_children():
		c.free()
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var node := scene.instantiate() as Node3D
	if node == null:
		return
	for child: Node in node.find_children("*_fern", "", true, false):
		child.free()
	_switch_off(node)
	_dim(node)
	_holder.add_child(node)
	var box := _aabb_of(node)
	var center := box.get_center()
	var dist := maxf(box.size.length(), 0.4) * 1.7
	_cam.position = center + Vector3(0.65, 0.48, -1.0).normalized() * dist
	_cam.look_at(center)
	_cam.far = dist * 4.0
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_png(OUT_DIR + id + ".png")


## Running water and glowing plates are only there while switched on; lamps stay.
static func _switch_off(node: Node3D) -> void:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var extras: Dictionary = n.get_meta("extras", {})
		if not bool(extras.get("standard_an", true)) and str(extras.get("effekt", "")) != "licht":
			(n as MeshInstance3D).visible = false


static func _dim(node: Node3D) -> void:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.get_active_material(i) as StandardMaterial3D
			if mat == null or not mat.emission_enabled or mat.emission_texture != null:
				continue
			if mat.emission_energy_multiplier <= GLOW_MAX:
				continue
			mat = mat.duplicate() as StandardMaterial3D
			mat.emission_energy_multiplier = GLOW_MAX
			mat.albedo_color = mat.albedo_color.lerp(mat.emission, 0.5) * 0.8
			mat.albedo_color.a = 1.0
			mi.set_surface_override_material(i, mat)


static func _aabb_of(root_node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n: Node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
