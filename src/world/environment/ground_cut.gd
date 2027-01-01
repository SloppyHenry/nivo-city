class_name GroundCut
extends RefCounted
## Where the flat surroundings ([WorldGround]) must open for the beds of map waters: they lie
## lower than its layers and would hide behind them. The fine terrain mesh marks the grid
## squares per tile ([method TerrainTileMesher.build]); here they become one mask.

## Mask texels per terrain tile and direction (2 m).
const PER := HeightField.TILE * WaterBed.RIVER_SUB
## Blocks per terrain tile and direction for [member GroundTiles] flags (64 m).
const BLOCKS := 4

## Mask of the shown map, for a [WorldGround] built later; empty = no openings.
static var current := {}

var _tiles := {}
var _changed := false
## Cells of the sea and their texture (null without a sea), kept while they stay the same.
var _sea_cells := PackedByteArray()
var _sea: ImageTexture


## Squares [param marks] (n², 1 = open) of terrain tile [param t]; empty = none.
func set_tile(t: Vector2i, marks: PackedByteArray) -> void:
	if marks == _tiles.get(t, PackedByteArray()):
		return
	if marks.is_empty():
		_tiles.erase(t)
	else:
		_tiles[t] = marks
	_changed = true


## Hands a changed mask to the surroundings in the tree of [param node].
func publish(node: Node, f: HeightField) -> void:
	if not _changed or not node.is_inside_tree():
		return
	_changed = false
	current = mask(f)
	node.get_tree().call_group(WorldGround.GROUP, &"cut_for_map", current)


## {"texture", "origin", "size", "blocks": Array[Rect2]} over all marked tiles; empty if none.
## With a sea also "sea" (texture of its cells) with "sea_box" ("origin", "size") and "beyond"
## (areas outside the map where it goes on, from the middle of the last cells, where the terrain
## mesh ends).
func mask(f: HeightField) -> Dictionary:
	if _tiles.is_empty():
		return {}
	var box := Rect2i(_tiles.keys()[0] as Vector2i, Vector2i.ONE)
	for t: Vector2i in _tiles:
		box = box.merge(Rect2i(t, Vector2i.ONE))
	var img := Image.create_empty(box.size.x * PER, box.size.y * PER, false, Image.FORMAT_L8)
	var blocks: Array[Rect2] = []
	var first := f.center_of(0, 0)
	var edge := HeightField.TILE * f.cell
	for t: Vector2i in _tiles:
		var part := _image(_tiles[t])
		img.blit_rect(part, Rect2i(0, 0, PER, PER), (t - box.position) * PER)
		_add_blocks(blocks, part, first + Vector2(t) * edge, edge / BLOCKS)
	var out := {
		"texture": ImageTexture.create_from_image(img),
		"origin": first + Vector2(box.position) * edge,
		"size": Vector2(box.size) * edge,
		"blocks": blocks,
	}
	_see_sea(f)
	if _sea != null:
		out["sea"] = _sea
		out["sea_box"] = {"origin": f.origin, "size": f.area().size}
	WaterQuery.follow(f)
	out["beyond"] = WaterQuery.sea_beyond(SeaView.REACH, f.cell * 0.5)
	return out


func _see_sea(f: HeightField) -> void:
	var size := Vector2i(f.cols, f.rows)
	if f.water == _sea_cells and (_sea == null or Vector2i(_sea.get_size()) == size):
		return
	_sea_cells = f.water.duplicate()
	_sea = null
	if f.water.find(1) < 0:
		return
	# One cell more all around, like the sheet of the sea under its banks: no strip of the city
	# water, which lies higher, stays in front of a quay.
	var bytes := f.water.duplicate()
	if ClassDB.class_exists(WaterQuery.NATIVE):
		bytes = ClassDB.class_call_static(WaterQuery.NATIVE, &"grown", bytes, f.cols, f.rows)
	for i: int in bytes.size():
		bytes[i] = 255 if bytes[i] != 0 else 0
	var sea := Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_L8, bytes)
	_sea = ImageTexture.create_from_image(sea)


static func _image(marks: PackedByteArray) -> Image:
	var n := roundi(sqrt(marks.size()))
	var bytes := marks.duplicate()
	for i: int in bytes.size():
		bytes[i] *= 255
	var img := Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes)
	if n != PER:
		img.resize(PER, PER, Image.INTERPOLATE_NEAREST)
	return img


## Blocks of the tile at [param at] with an opening ([param size] m each).
static func _add_blocks(out: Array[Rect2], img: Image, at: Vector2, size: float) -> void:
	var px := PER / BLOCKS
	for z: int in BLOCKS:
		for x: int in BLOCKS:
			var used := img.get_region(Rect2i(x * px, z * px, px, px))
			if used.get_data().find(255) >= 0:
				out.append(Rect2(at + Vector2(x, z) * size, Vector2.ONE * size))


## Tells city water or its mist ([param mat]) where the map of [param mask] has a sea of its own.
static func show_sea(mat: ShaderMaterial, mask: Dictionary) -> void:
	var box: Dictionary = mask.get("sea_box", {})
	mat.set_shader_parameter(&"sea_cells", mask.get("sea"))
	mat.set_shader_parameter(&"sea_origin", box.get("origin", Vector2.ZERO))
	mat.set_shader_parameter(&"sea_size", box.get("size", Vector2.ZERO))


## Outlines of the areas outside the map where its sea goes on.
static func beyond(mask: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for r: Rect2 in mask.get("beyond", []):
		var b := Vector2(r.end.x, r.position.y)
		out.append(PackedVector2Array([r.position, b, r.end, Vector2(r.position.x, r.end.y)]))
	return out
