class_name CornerStones
extends RefCounted
## Quoins on the corner pilasters of houses: real stones, long and short in turn, that stand a few
## centimetres proud of the wall. They belong to the near mesh only, in the colours and tiles of the
## pilaster. `tools/facades/corners.py` finds the places; the models themselves stay as they are.

const TABLE := FacadeTiles.DIR + "corners.json"
const STONE_M := 0.5
const GAP_M := 0.03
const BEVEL_M := 0.022
## How far the long and the short stones stand out.
const PROUD_M := Vector2(0.055, 0.04)
## Length of the short stones, as part of the long ones.
const SHORT := 0.7
const INTO_WALL_M := 0.01

static var _table: Dictionary = {}


## Row of the table for the model [param key]; empty without quoins or if the model has changed.
static func of(key: String) -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var row: Dictionary = _table.get(key, {})
	return row if row.is_empty() or fits(key, row) else {}


## Whether [param row] was made for the present model file (exported games have no file to compare).
static func fits(key: String, row: Dictionary) -> bool:
	var file := FileAccess.open(BuildingAssets.path(key), FileAccess.READ)
	return file == null or file.get_length() == int(row["size"])


## The merged near mesh [param mesh] of [param key] with its quoins; colours come from [param root].
static func added(mesh: ArrayMesh, root: Node, key: String) -> ArrayMesh:
	var row := of(key)
	if row.is_empty() or mesh.surface_get_material(0) != SurfaceMerger.material():
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	append(arrays, row, _colors(root), FacadeTiles.of(key))
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, mesh.surface_get_material(0))
	for i: int in range(1, mesh.get_surface_count()):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


## Appends the stones of [param row] to the columns of a merged surface.
static func append(arrays: Array, row: Dictionary, colors: Dictionary, tiles: Dictionary) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uvs := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	uvs.resize(verts.size())
	for c: Array in row["corners"]:
		var stones: String = c[7]
		for k: int in stones.length():
			if stones[k] == ".":
				continue
			var material: String = row["materials"][int(stones[k])]
			var from := verts.size()
			_stone(verts, normals, index, c, k)
			for i: int in verts.size() - from:
				tints.append(Color(colors.get(material, Color.WHITE), 0.0))
				uvs.append(tiles.get(material, Vector2.ZERO))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = index
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	# The engine hands out made-up tangents with the normals; the material needs none.
	arrays[Mesh.ARRAY_TANGENT] = null


## Stone [param k] of the corner [param c], a cushion bent around the edge.
static func _stone(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	index: PackedInt32Array,
	c: Array,
	k: int
) -> void:
	var long := k % 2 == 1
	var low: float = c[4] + k * STONE_M + GAP_M / 2.0
	var proud := PROUD_M.x if long else PROUD_M.y
	var reach_x: float = c[5] * (SHORT if long else 1.0)
	var reach_z: float = c[6] * (1.0 if long else SHORT)
	var inner := proud - BEVEL_M
	var into := -INTO_WALL_M
	# Outline from above, as distances out of the corner: face to x, face to z, foot of the slopes.
	var face_x := [Vector2(proud, BEVEL_M - reach_z), Vector2(proud, inner)]
	var face_z := [Vector2(inner, proud), Vector2(BEVEL_M - reach_x, proud)]
	var foot := [Vector2(into, -reach_z), Vector2(into, into), Vector2(-reach_x, into)]
	var flat := Vector2(low + BEVEL_M, low + STONE_M - GAP_M - BEVEL_M)
	var wide := Vector2(low, low + STONE_M - GAP_M)
	var polygons: Array[Array] = [
		_upright(face_x[0], face_x[1], flat, flat),
		_upright(face_x[1], face_z[0], flat, flat),
		_upright(face_z[0], face_z[1], flat, flat),
		_upright(foot[0], face_x[0], wide, flat),
		_upright(face_z[1], foot[2], flat, wide),
	]
	for top: int in 2:
		polygons.append(
			[_at(foot[0], wide[top]), _at(foot[1], wide[top]), _at(face_x[1], flat[top])]
		)
		polygons[-1].append(_at(face_x[0], flat[top]))
		polygons.append(
			[_at(foot[1], wide[top]), _at(foot[2], wide[top]), _at(face_z[1], flat[top])]
		)
		polygons[-1].append(_at(face_z[0], flat[top]))
		polygons.append(
			[_at(foot[1], wide[top]), _at(face_z[0], flat[top]), _at(face_x[1], flat[top])]
		)
	var middle := Vector3(-0.1, low + STONE_M / 2.0, -0.1)
	for p: Array in polygons:
		_polygon(verts, normals, index, p, middle, c)


static func _upright(a: Vector2, b: Vector2, a_y: Vector2, b_y: Vector2) -> Array:
	return [_at(a, a_y.x), _at(b, b_y.x), _at(b, b_y.y), _at(a, a_y.y)]


static func _at(plan: Vector2, y: float) -> Vector3:
	return Vector3(plan.x, y, plan.y)


## Flat polygon facing away from [param middle], turned from the corner's own axes into the model.
static func _polygon(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	index: PackedInt32Array,
	points: Array,
	middle: Vector3,
	c: Array
) -> void:
	var normal := ((points[1] - points[0]) as Vector3).cross(points[2] - points[0]).normalized()
	var turned := normal.dot((points[0] as Vector3) - middle) < 0.0
	if turned:
		normal = -normal
	var side := Vector3(c[2], 1.0, c[3])
	# Godot's front faces run clockwise; mirroring one axis turns them once more.
	var clockwise := turned != (side.x * side.z < 0.0)
	var base := verts.size()
	for p: Vector3 in points:
		verts.append(p * side + Vector3(c[0], 0.0, c[1]))
		normals.append(normal * side)
	for i: int in range(1, points.size() - 1):
		var pair := [i, i + 1] if clockwise else [i + 1, i]
		index.append_array([base, base + pair[0], base + pair[1]])


## Material name -> colour of the model below [param root].
static func _colors(root: Node) -> Dictionary:
	var out := {}
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s: int in part.mesh.get_surface_count():
			var mat := part.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null:
				out[mat.resource_name] = mat.albedo_color
	return out
