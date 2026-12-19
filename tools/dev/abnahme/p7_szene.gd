class_name P7Szene
extends RefCounted
## Daylight scene of the street engine run: street surfaces with brightened palette
## colors, sun, camera, screenshots to `.tmp/shots/`.

const SHOTS := "res://.tmp/shots"

var root: Node3D
var cam: Camera3D
var tree: SceneTree


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree
	root = Node3D.new()
	tree.root.add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NeonPalette.CITY_MIST
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.CITY_GRADE_HIGH
	env.ambient_light_energy = 0.7
	cam = Camera3D.new()
	cam.environment = env
	cam.far = 6000.0
	root.add_child(cam)
	cam.current = true


## Adds a surface with a brightened palette color.
func add(surf: StreetMesher.Surface, color: Color, lift: float = 0.0) -> void:
	if surf.tris == 0:
		return
	var inst := MeshInstance3D.new()
	inst.mesh = RoadStore.mesh_of(surf)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(lift)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	inst.material_override = mat
	root.add_child(inst)


## Street surfaces and markings of one build.
func add_streets(meshes: StreetMesher.MeshSet, marks: StreetMarkings.MarkingSet) -> void:
	add(meshes.asphalt, NeonPalette.ASPHALT, 0.3)
	add(meshes.curb, NeonPalette.CURB, 0.55)
	add(meshes.sidewalk, NeonPalette.SIDEWALK, 0.45)
	add(marks.white, NeonPalette.MARKING_WHITE)
	add(marks.yellow, NeonPalette.MARKING_YELLOW)
	add(marks.median, NeonPalette.GRASS, 0.2)


## Screenshot from [eye] onto [at], saved as `p7_<name>.png`.
func shot(name: String, at: Vector3, eye: Vector3, size: Vector2i = Vector2i(1600, 1000)) -> void:
	DisplayServer.window_set_size(size)
	tree.root.size = size
	cam.look_at_from_position(eye, at)
	for i: int in 8:
		await tree.process_frame
	DirAccess.make_dir_recursive_absolute(SHOTS)
	tree.root.get_texture().get_image().save_png("%s/p7_%s.png" % [SHOTS, name])


## Near view of a spot (oblique, about 40 m away).
func near(name: String, at: Vector3, size: Vector2i = Vector2i(1600, 1000)) -> void:
	await shot(name, at, at + Vector3(-22, 28, 30), size)


## View straight down from [h] m (seams and kinks read best from above).
func top(name: String, at: Vector3, h: float) -> void:
	await shot(name, at, at + Vector3(0, h, 0.01))
