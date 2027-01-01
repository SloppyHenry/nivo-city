class_name DoorLeaf
extends RefCounted
## Look of the entrance door leaves: the plain slabs of the models become doors with a texture and
## a pane to a lit room behind ([constant SHADER]). Homes have wooden leaves in a few colors, shops
## glass doors. One look for all houses, nothing is part of the single models.

const SHADER := preload("res://assets/shaders/door_leaf.gdshader")
## Leaves of these sizes (m) are doors one walks through, not gates or hatches.
const WIDTH := Vector2(0.6, 1.8)
const HEIGHT := Vector2(1.8, 3.2)
const THICK := 0.4
## Thickness of the new leaf (m); its front stays where the old one was.
const SLAB := 0.06
## Most materials of a plain slab.
const PLAIN := 3
## Kinds of entrances that lead to flats, and tall houses whose lobby has glass doors.
const TO_FLATS: PackedStringArray = ["haus", "wohnen", "lobby"]
const TOWERS: PackedStringArray = ["hochhaeuser", "wolkenkratzer"]
## Style -> [glass door, room behind it (`room_kind`)].
const STYLES: Dictionary[String, Array] = {
	"wood": [0.0, 2.0], "wares": [1.0, 0.0], "guests": [1.0, 1.0], "hall": [1.0, 2.0]
}
## Colors of wooden leaves.
const PAINTS: Array[Color] = [
	NeonPalette.WINDOW_FRAMES[2],
	NeonPalette.TREE_LEAF_ALT,
	NeonPalette.LEAF_AUTUMN_DARK,
	NeonPalette.LEAF_WINTER,
]

static var _materials: Dictionary[String, ShaderMaterial] = {}


## Replaces the slabs in [param parts] ([method EntranceDoors.parts]) of model [param key].
static func dress(parts: Array, key: String, entrances: Array[Dictionary]) -> void:
	for part: Dictionary in parts:
		var e := _entrance_of(str(part["name"]), entrances)
		var box: AABB = (part["xf"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
		if e.is_empty() or not EntranceLamps.KINDS.has(str(e["art"])):
			continue
		if not _is_slab(part["mesh"], box, e["dir"]):
			continue
		var out := Vector3(e["dir"].x, 0.0, e["dir"].y)
		var right := Vector3.UP.cross(out)
		var size := Vector2(absf(box.size.dot(right.abs())), box.size.y)
		var middle := box.get_center()
		var depth := absf(box.size.dot(out.abs()))
		var at := middle + out * (depth - SLAB) * 0.5 - Vector3.UP * size.y * 0.5
		part["mesh"] = _mesh(size, right.dot(middle - (e["pos"] as Vector3)))
		part["xf"] = Transform3D(Basis(right, Vector3.UP, out), at)
		part["style"] = style_of(key, str(e["art"]))


## Key of [constant STYLES] for the leaves of an entrance of kind [param art].
static func style_of(key: String, art: String) -> String:
	var kind := HouseKind.of(key)
	if TO_FLATS.has(art) and kind != HouseKind.SPECIAL and not TOWERS.has(key.get_slice("/", 0)):
		return "wood"
	if kind != HouseKind.SHOP or TO_FLATS.has(art):
		return "hall"
	return "guests" if ShopRooms.has_guests(key) else "wares"


## Material of a leaf in [param style] for the house at [param place]: neighbours differ.
## [param clear]: one looks through the pane into the loaded room.
static func material(style: String, place: Vector3, clear := false) -> ShaderMaterial:
	var paint := absi(hash(Vector2i(place.x as int, place.z as int))) % PAINTS.size()
	var id := "%s%d%s" % [style, paint if style == "wood" else 0, "+" if clear else ""]
	if not _materials.has(id):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter(&"shop_warm", NeonPalette.LAMP_WARM)
		mat.set_shader_parameter(&"shop_wood", NeonPalette.TREE_TRUNK)
		mat.set_shader_parameter(&"entrance_warm", NeonPalette.LAMP_WARM)
		mat.set_shader_parameter(&"hall_wall", NeonPalette.WINDOW_CREAM)
		mat.set_shader_parameter(&"leaf_color", PAINTS[paint])
		mat.set_shader_parameter(&"metal_color", NeonPalette.UMBRELLA_POLE)
		mat.set_shader_parameter(&"glazed", STYLES[style][0])
		mat.set_shader_parameter(&"room_kind", STYLES[style][1])
		mat.set_shader_parameter(&"clear", float(clear))
		ShopPictures.dress(mat)
		_materials[id] = mat
	return _materials[id]


static func _entrance_of(leaf: String, entrances: Array[Dictionary]) -> Dictionary:
	for e: Dictionary in entrances:
		for door: String in e["doors"]:
			if leaf.ends_with("_" + door) and not leaf.contains(EntranceDoors.HANDLE):
				return e
	return {}


static func _is_slab(mesh: Mesh, box: AABB, dir: Vector2) -> bool:
	var out := Vector3(absf(dir.x), 0.0, absf(dir.y))
	var width := box.size.dot(Vector3(out.z, 0.0, out.x))
	return (
		mesh.get_surface_count() <= PLAIN
		and box.size.dot(out) <= THICK
		and width >= WIDTH.x
		and width <= WIDTH.y
		and box.size.y >= HEIGHT.x
		and box.size.y <= HEIGHT.y
	)


## Slab of [param size] standing on its origin, front towards +z; [param beside]: its middle is
## this far (m) from the middle of the entrance. Vertex data: see the shader.
static func _mesh(size: Vector2, beside: float) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, SLAB)
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs := PackedVector2Array()
	var sizes := PackedVector2Array()
	var colors := PackedColorArray()
	for i: int in verts.size():
		uvs.append(Vector2(verts[i].x / size.x + 0.5, verts[i].y / size.y + 0.5))
		sizes.append(size)
		var side := 1.0 if normals[i].z > 0.5 else (0.5 if normals[i].z < -0.5 else 0.0)
		colors.append(Color(clampf((beside + 4.0) / 8.0, 0.0, 1.0), 0.0, 0.0, side))
		verts[i].y += size.y * 0.5
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = sizes
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
