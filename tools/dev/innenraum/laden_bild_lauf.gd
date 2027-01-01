extends Node
## Sequence for [code]laden_bild.gd[/code].

const SIZE := Vector2i(256, 144)
## Pictures beside each other in the file.
const ACROSS := 4
## The camera stands this far in front of the room, so high above its floor (m).
const EYE_BACK := 5.0
const EYE_UP := 1.5
## Same as `shop_picture_peak`.
const PEAK := 2.0
const DEPTH := preload("res://tools/dev/innenraum/laden_tiefe.gdshader")

var _view := SubViewport.new()
var _cam := Camera3D.new()
var _sheet := MeshInstance3D.new()
var _loader := InteriorLoader.new()
var _pictures: Array[Image] = []
var _boxes: Array = []
var _houses := {}


func start() -> void:
	_set_up()
	for model: String in StoreRules.rooms():
		if not StoreRefit.follows(model):
			continue
		for business: String in ShopPictures.choices(model):
			await _take(model, business)
	_save()
	print("LADENBILD FERTIG: %d Bilder für %d Läden" % [_pictures.size(), _houses.size()])


func _set_up() -> void:
	InteriorFurniture.preload_models()
	_loader.use_threads = false
	_loader.catalog = InteriorCatalog.load_file()
	StoreRooms.fix_doors(_loader.catalog)
	add_child(_loader)
	_view.size = SIZE * 2
	_view.own_world_3d = true
	_view.use_hdr_2d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	# The light of the night, but plain numbers: the game itself adds glow, haze and curve.
	var night := NightEnvironment.new()
	_view.add_child(night)
	var env := night.environment.duplicate() as Environment
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.adjustment_enabled = false
	env.ssr_enabled = false
	_cam.environment = env
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_view.add_child(_cam)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_sheet.mesh = quad
	_sheet.extra_cull_margin = 16384.0
	var mat := ShaderMaterial.new()
	mat.shader = DEPTH
	mat.render_priority = 100
	_sheet.material_override = mat
	_sheet.visible = false
	_cam.add_child(_sheet)
	_sheet.position.z = -1.0


func _take(model: String, business: String) -> void:
	var named := "%s=%s" % [model, business]
	var kind := ShopRules.kind(ShopPictures.wares(named))
	var shop := StoreView.create("", named, kind)
	if shop == null:
		print("LADENBILD %s: kein Raum" % named)
		return
	_loader.request(model, 0)
	var data := _loader.floor_data(model, 0)
	var room := InteriorRoom.new(true)
	_view.add_child(room)
	room.show_floor(_loader.model(model), data)
	StoreLight.calm(room, shop.plan)
	room.add_child(shop)
	for label: Node in shop.find_children("*", "Label3D", true, false):
		(label as Label3D).visible = false
	var first := _pictures.size()
	var ground := float(shop.plan["boden"])
	for r: Rect2 in StoreRefit.areas(model):
		await _shoot(room, r, ground)
	_houses[named] = {
		"first": first, "count": _pictures.size() - first, "plan": ShopPictures.fingerprint(named)
	}
	print("LADENBILD %s: %s" % [named, _houses[named]])
	room.queue_free()
	await get_tree().process_frame


func _shoot(room: InteriorRoom, r: Rect2, ground: float) -> void:
	var middle := r.get_center()
	room.follow(Vector3(middle.x, ground, middle.y))
	var eye := Vector3(middle.x, ground + EYE_UP, r.position.y - EYE_BACK)
	_cam.global_transform = Transform3D(Basis(Vector3.UP, PI), eye)
	# The picture is as wide as the front of the room and as high as the room.
	var up := room.model.floor_height - InteriorLights.CEILING - ground
	var offset := Vector2(0.0, up * 0.5 - EYE_UP)
	_cam.set_frustum(r.size.x, offset, EYE_BACK, EYE_BACK + r.size.y + 6.0)
	_cam.make_current()
	# A frustum keeps the shape of its picture: the viewport gets the shape of the room.
	_view.size = Vector2i(SIZE.x * 2, roundi(SIZE.x * 2 * up / r.size.x))
	await _frames(40)  # the lamps fade in
	var light := _view.get_texture().get_image()
	var mat := _sheet.material_override as ShaderMaterial
	mat.set_shader_parameter(&"eye", EYE_BACK)
	mat.set_shader_parameter(&"deep", r.size.y)
	_sheet.visible = true
	await _frames(4)
	var depth := _view.get_texture().get_image()
	_sheet.visible = false
	_pictures.append(_packed(light, depth))
	var from := r.position
	var box := [from.x, from.y, r.end.x, r.end.y, ground, ground + up, EYE_BACK, ground + EYE_UP]
	_boxes.append(box)


## Light as the square root of its share of [constant PEAK], depth in alpha. The camera looks
## along +z, so its picture is mirrored back to the x of the house.
func _packed(light: Image, depth: Image) -> Image:
	light.flip_x()
	depth.flip_x()
	light.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	depth.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var c := light.get_pixel(x, y)
			var rgb := Vector3(c.r, c.g, c.b) / PEAK
			rgb = rgb.clamp(Vector3.ZERO, Vector3.ONE)
			var d := depth.get_pixel(x, y).r
			out.set_pixel(x, y, Color(sqrt(rgb.x), sqrt(rgb.y), sqrt(rgb.z), d))
	return out


func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ShopPictures.DIR)
	var rows := ceili(float(_pictures.size()) / ACROSS)
	var all := Image.create_empty(SIZE.x * ACROSS, SIZE.y * rows, false, Image.FORMAT_RGBA8)
	for i: int in _pictures.size():
		@warning_ignore("integer_division")
		var at := Vector2i(i % ACROSS * SIZE.x, i / ACROSS * SIZE.y)
		all.blit_rect(_pictures[i], Rect2i(Vector2i.ZERO, SIZE), at)
	all.save_png(ShopPictures.PICTURES)
	var out := FileAccess.open(ShopPictures.INDEX, FileAccess.WRITE)
	out.store_string(JSON.stringify({"houses": _houses, "rooms": _boxes}, "\t") + "\n")
	var set_up := FileAccess.get_file_as_string("res://assets/textures/facades/tiles_2m.png.import")
	var own := ConfigFile.new()
	own.parse(set_up)
	for part: String in ["remap", "deps"]:
		own.erase_section(part)
	own.set_value("remap", "importer", "2d_array_texture")
	own.set_value("remap", "type", "CompressedTexture2DArray")
	own.set_value("params", "slices/horizontal", ACROSS)
	own.set_value("params", "slices/vertical", rows)
	own.save(ShopPictures.PICTURES + ".import")


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame
