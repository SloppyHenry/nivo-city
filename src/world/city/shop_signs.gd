class_name ShopSigns
extends Node3D
## The signs of the shops: a board with picture and lettering above the door and an upright sign
## across the wall. What a sign shows and where it hangs is decided in Rust (`ShopSignsNative`)
## from the business of the house ([HouseKind]); this draws it, one set of batches per cell.
## [method sync] rebuilds only cells whose shops changed, so the map editor can call it often.

const NATIVE := &"ShopSignsNative"
const LETTERS := "res://resources/config/neon_letters.json"
const LETTERS_ATLAS := "res://assets/textures/neon/letters.png"
const LETTER_SHADER := preload("res://assets/shaders/neon_letters.gdshader")
## Edge of a cell (m), the same as one batch of [QuarterBatchNode].
const CELL := CityNeon.SPACING * QuarterBatchNode.CELLS
## Letters are too small to read beyond this (m).
const LETTERS_END := 140.0

## Material of the pictures, shared with [CityNeon], which lets it swell.
var picture_material: ShaderMaterial
var pool_material: ShaderMaterial
var _letter_material: ShaderMaterial
var _native: RefCounted
## Cell -> text that names its shops with their changes.
var _built: Dictionary[Vector2i, String] = {}
## Cell -> {"node", "points", "colors"}.
var _cells: Dictionary[Vector2i, Dictionary] = {}


## Signs without houses yet; null without the native library.
static func create(pictures: ShaderMaterial, pools: ShaderMaterial) -> ShopSigns:
	if not ClassDB.class_exists(NATIVE):
		return null
	var node := ShopSigns.new()
	node.name = "ShopSigns"
	node.picture_material = pictures
	node.pool_material = pools
	node._letter_material = ShaderMaterial.new()
	node._letter_material.shader = LETTER_SHADER
	node._letter_material.set_shader_parameter(&"atlas", load(LETTERS_ATLAS))
	node._native = ClassDB.instantiate(NATIVE)
	node._native.call(
		&"setup",
		FileAccess.get_file_as_string(NeonMotifs.FILE),
		FileAccess.get_file_as_string(LETTERS),
		AssetLanguage.active() == "en"
	)
	return node


## Hangs the signs of all shops in [param houses]; true if anything changed.
func sync(houses: Array[GlbPlacement]) -> bool:
	var shops := _by_cell(houses)
	var changed := false
	for cell: Vector2i in _built.keys():
		if not shops.has(cell):
			_clear(cell)
			changed = true
	for cell: Vector2i in shops:
		var text := _describe(shops[cell])
		if _built.get(cell, "") != text:
			_clear(cell)
			_build(cell, shops[cell])
			_built[cell] = text
			changed = true
	return changed


## Lamps in front of the signs.
func light_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for cell: Dictionary in _cells.values():
		out.append_array(cell["points"])
	return out


func light_colors() -> Array[Color]:
	var out: Array[Color] = []
	for cell: Dictionary in _cells.values():
		out.append_array(cell["colors"])
	return out


static func _by_cell(houses: Array[GlbPlacement]) -> Dictionary[Vector2i, Array]:
	var out: Dictionary[Vector2i, Array] = {}
	for p: GlbPlacement in houses:
		if not HouseKind.is_shop(p.group + "/" + p.model):
			continue
		var o := p.transform.origin
		var cell := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not out.has(cell):
			out[cell] = []
		out[cell].append(p)
	return out


## Middle of the door customers of [param key] use, along its front (x); NAN if it is not known.
## Houses with several entrances have one to the shop and others to the flats.
static func door_of(key: String) -> float:
	if StoreRules.rooms().has(key):
		return (StoreRules.door(key)["pos"] as Vector3).x
	for e: Dictionary in BuildingAssets.entrances(key):
		if e["art"] == "laden" and (e["dir"] as Vector2).y < -0.5:
			return (e["pos"] as Vector3).x
	return NAN


static func _describe(shops: Array) -> String:
	var out := PackedStringArray()
	for p: GlbPlacement in shops:
		var changes := "" if p.shop.is_empty() else JSON.stringify(p.shop)
		out.append("%s/%s%s%s" % [p.group, p.model, p.transform, changes])
	return "\n".join(out)


func _clear(cell: Vector2i) -> void:
	_built.erase(cell)
	if _cells.has(cell):
		var node: Node = _cells[cell]["node"]
		_cells.erase(cell)
		remove_child(node)
		node.queue_free()


func _build(cell: Vector2i, shops: Array) -> void:
	for p: GlbPlacement in shops:
		var key := p.group + "/" + p.model
		_native.call(&"at_door", door_of(key))
		_native.call(
			&"add",
			InteriorGame.site_id(key, p.transform),
			"" if p.shop.is_empty() else JSON.stringify(p.shop),
			p.transform,
			BuildingAssets.lettering(key),
			BuildingAssets.neon_spots(key),
			BuildingAssets.rect(key)
		)
	var signs: Dictionary = _native.call(&"take")
	var node := Node3D.new()
	node.name = "Cell%d_%d" % [cell.x, cell.y]
	_boards(node, signs["boards"])
	write(node, signs["letters"]).end_override = LETTERS_END
	_pools(node, signs["pools"])
	var points: Array[Vector3] = []
	points.assign(signs["lamps"]["points"])
	var colors := _palette(signs["lamps"]["colors"], true)
	_cells[cell] = {"node": node, "points": points, "colors": colors}
	add_child(node)


func _boards(node: Node3D, items: Dictionary) -> void:
	var box := BoxMesh.new()
	box.material = picture_material
	var customs: Array[Color] = []
	var motifs: PackedInt32Array = items["motifs"]
	var rims: PackedFloat32Array = items["rims"]
	for i: int in motifs.size():
		customs.append(Color(motifs[i], 0.0, rims[i], NeonMotifs.level(motifs[i])))
	var colors := _palette(items["colors"], false)
	_batch(node, "Boards", box, items, colors, customs)


## Puts the letters [param items] into [param node]: transforms, colors, uvs.
func write(node: Node3D, items: Dictionary) -> QuarterBatchNode:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _letter_material
	var uvs: Array[Color] = []
	uvs.assign(items["uvs"])
	var colors := _palette(items["colors"], false)
	return _batch(node, "Letters", quad, items, colors, uvs)


func _pools(node: Node3D, items: Dictionary) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = pool_material
	var transforms: Array = items["transforms"]
	for i: int in transforms.size():
		transforms[i] = (transforms[i] as Transform3D).translated(Vector3.UP * CityNeon.POOL_Y)
	var none: Array[Color] = []
	var colors := _palette(items["colors"], true)
	var batch := _batch(node, "Pools", plane, items, colors, none)
	batch.end_override = CityNeon.POOL_END
	StreetLight.replaces(batch)
	StreetLight.set_signs(batch, transforms, colors)


func _batch(
	node: Node3D,
	label: String,
	mesh: Mesh,
	items: Dictionary,
	colors: Array[Color],
	customs: Array[Color]
) -> QuarterBatchNode:
	var transforms: Array[Transform3D] = []
	transforms.assign(items["transforms"])
	var batch := QuarterBatchNode.build(
		label, mesh, transforms, colors, customs, null, CityNeon.SPACING, QuarterBatchNode.ROLE_MID
	)
	batch.disable_shadows()
	node.add_child(batch)
	return batch


## Colors by number; [param light]: as they fall on wall and street.
static func _palette(numbers: PackedInt32Array, light: bool) -> Array[Color]:
	var out: Array[Color] = []
	for i: int in numbers:
		var color := NeonPalette.NEON_COLORS[i]
		out.append(CityNeon._shine(color) if light else color)
	return out
