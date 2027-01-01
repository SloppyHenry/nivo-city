class_name FacadeTiles
extends RefCounted
## Tiles on the outside of buildings (`assets/textures/facades`): grey pictures that take the colour
## of the wall. The merged near mesh holds the tiles of each vertex in its UVs (x walls, y tops,
## 0 = none); the shader lays them over the model in metres, so the models need no UVs of their own.
## `tools/facades/assign.py` writes the table, `tools/facades/atlas.py` the pictures.

const DIR := "res://assets/textures/facades/"
const TABLE := DIR + "tiles.json"
const LAYERS := DIR + "layers.json"

static var _table: Dictionary = {}
static var _layers: Dictionary = {}


## Material name -> Vector2(layer + 1 of the walls, of the tops) for the model [param key].
static func of(key: String) -> Dictionary:
	if _table.is_empty():
		_table = _read(TABLE)
	var out := {}
	var walls: Dictionary = _table.get(key, {})
	for m: String in walls:
		var pair: Array = walls[m]
		out[m] = Vector2(names().find(pair[0]) + 1, names().find(pair[1]) + 1)
	return out


static func has(key: String) -> bool:
	return not of(key).is_empty()


## Tile names in the order of the layers.
static func names() -> Array:
	if _layers.is_empty():
		_layers = _read(LAYERS)
		_layers["names"] = (_layers["layers"] as Array).map(
			func(l: Dictionary) -> String: return l["name"]
		)
	return _layers["names"]


## [param arrays] with the pair [param tile] in every UV.
static func stamped(arrays: Array, tile: Vector2) -> Array:
	var uvs := PackedVector2Array()
	uvs.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	uvs.fill(tile)
	var out := arrays.duplicate()
	out[Mesh.ARRAY_TEX_UV] = uvs
	return out


## Gives the shared building material its pictures.
static func dress(material: ShaderMaterial) -> void:
	names()
	material.set_shader_parameter("tiles_small", load(DIR + "tiles_2m.png"))
	material.set_shader_parameter("tiles_big", load(DIR + "tiles_8m.png"))
	material.set_shader_parameter("tiles_small_count", int(_layers["small"]))
	var depths := PackedFloat32Array()
	for l: Dictionary in _layers["layers"]:
		depths.append(l["depth"])
	material.set_shader_parameter("tile_depth", depths)
	material.set_shader_parameter("tile_size", sizes())


## Edge of one picture of each layer on the wall (m).
static func sizes() -> PackedFloat32Array:
	names()
	var out := PackedFloat32Array()
	for l: Dictionary in _layers["layers"]:
		out.append(l["size"])
	return out


static func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
