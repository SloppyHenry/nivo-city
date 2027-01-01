class_name ShopPictures
extends RefCounted
## What one sees through the panes of a shop from afar: pictures of exactly the rooms the houses
## have, one per model, business and room, made by `tools/dev/innenraum/laden_bild.gd`. Which
## house shows which stands in a small texture ([method sync]), so a change in the map editor
## changes the window with the sign. Near by the real room takes over ([OpenRooms]).

const DIR := "res://assets/textures/shops/"
const PICTURES := DIR + "rooms.png"
const INDEX := DIR + "rooms.json"
const NATIVE := HouseKind.NATIVE
## Rounding of the fingerprint of a plan (m), so all computers agree.
const GRID := 0.1

## "group/model=business" -> {first, count, plan}.
static var _index: Dictionary = {}
static var _boxes: ImageTexture = null
static var _table: ImageTexture = null
static var _shown: PackedVector4Array = []


## Gives [param material] (`shop_picture.gdshaderinc`) the pictures and the table.
static func dress(material: ShaderMaterial) -> void:
	_load()
	if _boxes == null:
		return
	material.set_shader_parameter(&"shop_table", _table)
	material.set_shader_parameter(&"shop_boxes", _boxes)
	material.set_shader_parameter(&"shop_pictures", load(PICTURES))


## The panes of all [param houses] show the rooms of their businesses.
static func sync(houses: Array[GlbPlacement]) -> void:
	_load()
	if _table == null:
		return
	var list := PackedVector4Array()
	for p: GlbPlacement in houses:
		var one := of(p)
		if not one.is_empty():
			var o := p.transform.origin
			list.append(Vector4(o.x, o.z, one["first"], one["count"]))
	if list != _shown:
		_shown = list
		_table.update(_table_image(list))


## Entry of the index for the house [param p]; {} without pictures.
static func of(p: GlbPlacement) -> Dictionary:
	var key := p.group + "/" + p.model
	if not StoreRefit.follows(key):
		return {}
	return _entry(with_business(HouseKind.named(p)))


## Name of a house with its business, also where it is the one of the model.
static func with_business(named: String) -> String:
	if named.contains("="):
		return named
	return "%s=%s" % [named, HouseKind.shop_of_model(named, {}).get("geschaeft", "")]


## Businesses the places of a map give [param model], its own first.
static func choices(model: String) -> PackedStringArray:
	return ClassDB.class_call_static(NATIVE, &"choices", model)


## Goods sold in [param named] ("group/model=business"); "" where nothing is sold.
static func wares(named: String) -> String:
	var known: Dictionary = HouseKind.businesses().get(named.get_slice("=", 1), {})
	return str(known.get("waren", ""))


## Says whether a picture still shows the plan it was taken of.
static func fingerprint(named: String) -> String:
	var plan := StoreRules.plan(named, wares(named))
	if plan.is_empty():
		return ""
	var out := PackedStringArray()
	for o: Dictionary in plan.get("orte", []):
		out.append("%s %s" % [o["teil"], _rounded([o["x"], o["y"], o["z"]])])
	for f: Dictionary in plan.get("faecher", []):
		out.append("%s %s" % [f["ware"], _rounded([f["x"], f["y"], f["z"]])])
	return "\n".join(out).md5_text().left(12)


static func _rounded(at: Array) -> String:
	var out := PackedStringArray()
	for v: Variant in at:
		out.append(str(roundi(float(v) / GRID + 0.013)))
	return ",".join(out)


static func _entry(named: String) -> Dictionary:
	_load()
	return _index.get(named, {})


static func _load() -> void:
	if _boxes != null or not FileAccess.file_exists(INDEX) or not ResourceLoader.exists(PICTURES):
		return
	if not ClassDB.class_has_method(NATIVE, &"picture_table"):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not data is Dictionary:
		return
	_index = data["houses"]
	var rooms: Array = data["rooms"]
	var image := Image.create_empty(2, rooms.size(), false, Image.FORMAT_RGBAF)
	for i: int in rooms.size():
		var r: Array = rooms[i]
		image.set_pixel(0, i, Color(r[0], r[1], r[2], r[3]))
		image.set_pixel(1, i, Color(r[4], r[5], r[6], r[7]))
	_boxes = ImageTexture.create_from_image(image)
	_table = ImageTexture.create_from_image(_table_image(PackedVector4Array()))


static func _table_image(list: PackedVector4Array) -> Image:
	var edge: int = ClassDB.class_call_static(NATIVE, &"picture_edge")
	var data: PackedFloat32Array = ClassDB.class_call_static(NATIVE, &"picture_table", list)
	return Image.create_from_data(edge, edge, false, Image.FORMAT_RGBAF, data.to_byte_array())
