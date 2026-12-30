extends SceneTree
## Renders the pictures of goods that have their own model ([ItemThumb], [constant MODELS])
## of every vehicle in [constant VEHICLES] and of everything the shops sell, as it stands on
## the shelf ([StoreShapes]).
## Needs a window (not headless):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/bilder/item_thumbs.gd
## Existing images stay, except with `--neu` (after new vehicle models: `--fahrzeuge`).

const OUT := "res://assets/textures/item_thumbs/%s.png"
const SIZE := 96
## Rendered larger and scaled down for smooth edges.
const SHOT := 384
## Ware → model.
const MODELS: Dictionary = {
	"bier": "res://assets/models/innen/nachtleben/hand_bierglas.glb",
	"cocktail": "res://assets/models/innen/nachtleben/hand_cocktail.glb",
}
const VEHICLES := "res://assets/models/fahrzeuge/"
## Vehicles face −Z: seen from the front, nose to the lower right.
const VEHICLE_VIEW := Vector3(1.0, 0.75, -1.05)
## Parts of a vehicle that are not in its picture (far model, collision).
const HIDDEN: PackedStringArray = ["_fern", "_kol_"]
## Goods on the shelf face −Z.
const GOODS_VIEW := Vector3(0.45, 0.45, -1.0)
## Free border around a vehicle, as a share of the picture.
const BORDER := 0.03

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
	await _vehicles(fresh or OS.get_cmdline_user_args().has("--fahrzeuge"))
	await _goods()
	quit()


## Everything on sale without a picture of its own; furniture stores show the real thing.
func _goods() -> void:
	var made := 0
	for kind: Dictionary in ShopRules.catalog():
		if str(kind["id"]) == "moebel":
			continue
		for ware: Dictionary in kind.get("sortiment", []):
			var id := str(ware["id"])
			var node := null if FileAccess.file_exists(OUT % id) else _on_shelf(ware)
			if node != null:
				_save(_cropped(await _picture(node, GOODS_VIEW, 1.95)), id)
				made += 1
	print("Bilder aus den Läden: %d neu" % made)


func _on_shelf(ware: Dictionary) -> Node3D:
	if str(ware.get("art", "")) == "moebel":
		return HomeFurnishing.instantiate_piece(str(ware["id"]))
	var size := StoreRules.size(str(ware["id"]))
	if size.is_empty() and str(ware.get("art", "")) != "kleidung":
		return null
	var root_node := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = StoreShapes.mesh_of(ware, size)
	root_node.add_child(mi)
	return root_node


func _vehicles(fresh: bool) -> void:
	var made := 0
	for file: String in ResourceLoader.list_directory(VEHICLES):
		var id := file.get_basename()
		if file.ends_with(".glb") and (fresh or not FileAccess.file_exists(OUT % id)):
			var img := await _picture(_scene(VEHICLES + file), VEHICLE_VIEW, 1.95)
			_save(_cropped(img), id)
			made += 1
	print("Fahrzeugbilder: %d neu" % made)


func _shoot(id: String) -> void:
	_save(await _picture(_scene(MODELS[id]), Vector3(0.45, 0.45, 1.0), 1.85), id)


func _save(img: Image, id: String) -> void:
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	img.save_png(OUT % id)


## The square around the visible part of [param img], with a border.
func _cropped(img: Image) -> Image:
	var used := img.get_used_rect()
	var side := ceili(maxi(used.size.x, used.size.y) * (1.0 + 2.0 * BORDER))
	var out := Image.create_empty(side, side, false, img.get_format())
	out.blit_rect(img, used, (Vector2i(side, side) - used.size) / 2)
	return out


func _scene(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate() as Node3D


## [param model] seen from [param view], [param away] times its size away; frees it.
func _picture(model: Node3D, view: Vector3, away: float) -> Image:
	_view.add_child(model)
	var box := AABB()
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := n as MeshInstance3D
		if _is_hidden(mesh.name):
			mesh.visible = false
			continue
		mesh.visibility_range_begin = 0.0
		mesh.visibility_range_end = 0.0
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var center := box.get_center()
	_cam.position = center + view.normalized() * box.size.length() * away
	_cam.look_at(center)
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _view.get_texture().get_image()
	model.free()
	return img


func _is_hidden(part: String) -> bool:
	for mark: String in HIDDEN:
		if part.contains(mark):
			return true
	return false
