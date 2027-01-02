class_name WindowCells
extends RefCounted
## Rooms behind the windows of a model for `window_life.gdshaderinc`: each side of the house is cut
## in the gaps between its panes, each storey is [constant STOREY] high. The near mesh carries the
## number of the room in the UVs of its panes, the far stage looks it up in a small picture of the
## same cuts, so that the same windows live near and far.

const STOREY := 3.0
## Panes that reach further than this (m) beyond a storey belong to no storey.
const SLACK := 0.1
## Share of such panes from which the lights of a house stay as they are (churches, halls).
const ODD := 0.05
## Smallest gap (m) between two panes, and the gap up to which two panes light one room.
const GAP := 0.02
const PAIR := 0.6
## A room is at most this wide (m); long bands of glass are cut evenly.
const WIDE := 3.2
## Picture for the far stage: texels of [constant TEXEL] m along a side, a row per side.
const TEXELS := 256
const TEXEL := 0.25
const MOST := 62
## Emission strength of window light (as in building_merged.gdshader).
const LIT := Vector2(0.1, 1.5)

## Borders of the rooms (m) on the sides +x, -x, +z, -z.
var cuts: Array[PackedFloat32Array] = []
## Lowest storey whose lights live, and whether flats are there.
var first := 0
var flats := false
## Otherwise all lights of the house stay as they are.
var alive := false


## The rooms of model [param key] after its flattened [param mesh].
static func of(mesh: ArrayMesh, key: String) -> WindowCells:
	var out := WindowCells.new()
	var kind := HouseKind.of(key)
	out.flats = HouseKind.has_flats(key)
	if out.flats and kind != HouseKind.HOME:
		out.first = 1 if kind == HouseKind.SHOP else 2
	var sides: Array[PackedVector2Array] = []
	for _i: int in 4:
		sides.append(PackedVector2Array())
	var odd := 0
	var count := 0
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat != null and mat.resource_name.contains(WindowGlow.NAME):
			var got := out._collect(mesh.surface_get_arrays(i), sides)
			odd += got.x
			count += got.y
	out.alive = count > 0 and odd <= count * ODD
	for side: PackedVector2Array in sides:
		out.cuts.append(borders(side))
	return out


## Adds the widths of all upright faces to their side; number of faces across storeys and of all.
func _collect(arrays: Array, sides: Array[PackedVector2Array]) -> Vector2i:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var odd := 0
	var count := 0
	for i: int in range(0, index.size() - 2, 3):
		var side := side_of(normals[index[i]])
		if side < 0:
			continue
		var a := points[index[i]]
		var b := points[index[i + 1]]
		var c := points[index[i + 2]]
		var low := minf(a.y, minf(b.y, c.y))
		var high := maxf(a.y, maxf(b.y, c.y))
		if high < first * STOREY:
			continue
		count += 1
		odd += int(floorf((low + SLACK) / STOREY) != floorf((high - SLACK) / STOREY))
		var along := Vector3(along_side(a, side), along_side(b, side), along_side(c, side))
		sides[side].append(
			Vector2(minf(along.x, minf(along.y, along.z)), maxf(along.x, maxf(along.y, along.z)))
		)
	return Vector2i(odd, count)


## 0..3 for +x, -x, +z, -z; -1 for floors and roofs.
static func side_of(normal: Vector3) -> int:
	var x := absf(normal.x)
	var z := absf(normal.z)
	if absf(normal.y) > maxf(x, z):
		return -1
	return (0 if normal.x > 0.0 else 1) if x > z else (2 if normal.z > 0.0 else 3)


static func along_side(point: Vector3, side: int) -> float:
	return point.z if side < 2 else point.x


## Borders between the rooms behind the panes [param panes] (from, to in m along the wall).
static func borders(panes: PackedVector2Array) -> PackedFloat32Array:
	var rooms := PackedVector2Array()
	for width: Vector2 in _joined(panes):
		var last := rooms.size() - 1
		var near := last >= 0 and width.x - rooms[last].y <= PAIR
		if near and width.y - rooms[last].x <= WIDE:
			rooms[last].y = width.y
		else:
			rooms.append(width)
	var out := PackedFloat32Array()
	for i: int in rooms.size():
		out.append(rooms[i].x - TEXEL if i == 0 else (rooms[i - 1].y + rooms[i].x) * 0.5)
		var parts := ceili((rooms[i].y - rooms[i].x) / WIDE - 0.05)
		for k: int in range(1, parts):
			out.append(lerpf(rooms[i].x, rooms[i].y, float(k) / parts))
	if not rooms.is_empty():
		out.append(rooms[-1].y + TEXEL)
	return out.slice(0, MOST)


## Overlapping and touching widths as one, in order.
static func _joined(panes: PackedVector2Array) -> PackedVector2Array:
	var sorted := panes.duplicate()
	sorted.sort()
	var out := PackedVector2Array()
	for p: Vector2 in sorted:
		if out.is_empty() or p.x > out[-1].y + GAP:
			out.append(p)
		else:
			out[-1].y = maxf(out[-1].y, p.y)
	return out


## Place [param at] (m) on [param side] as room number from 1 with its fraction; 0 outside.
func room_at(side: int, at: float) -> float:
	var list := cuts[side]
	var i := list.bsearch(at, false) - 1
	if i < 0 or i > list.size() - 2:
		return 0.0
	return 1.0 + i + (at - list[i]) / maxf(list[i + 1] - list[i], 0.001)


## What the shaders take besides the room: lowest storey and whether televisions run.
func _rule() -> float:
	return first * 2.0 + float(flats) + 1.0


## The merged [param mesh] ([SurfaceMerger]) with the rooms in the UVs of its panes, as numbers
## below 0 that no tile uses.
func marked(mesh: ArrayMesh) -> ArrayMesh:
	if not alive or mesh.surface_get_material(0) != SurfaceMerger.material():
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	uvs.resize(points.size())
	for i: int in points.size():
		var energy := tints[i].a * SurfaceMerger.ENERGY_SCALE
		if energy <= LIT.x or energy >= LIT.y:
			continue
		var side := side_of(normals[i])
		var room := room_at(side, along_side(points[i], side)) if side >= 0 else 0.0
		if room > 0.0:
			uvs[i] = Vector2(-room, -_rule())
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	# The engine hands out made-up tangents with the normals; the material needs none.
	arrays[Mesh.ARRAY_TANGENT] = null
	return _with_first(mesh, arrays)


static func _with_first(mesh: ArrayMesh, arrays: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, mesh.surface_get_material(0))
	for i: int in range(1, mesh.get_surface_count()):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


## The far stage [param mesh] ([FarMerger]) with the picture of the rooms in its materials.
func dressed(mesh: Mesh) -> Mesh:
	for i: int in mesh.get_surface_count() if alive else 0:
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		if mat != null and mat.shader.resource_path == FarMerger.SHADER_PATH:
			mat.set_shader_parameter("rooms_tex", ImageTexture.create_from_image(picture()))
			mat.set_shader_parameter("rooms_rule", _rule())
	return mesh


## Room numbers in the red channel, one row per side.
func picture() -> Image:
	var bytes := PackedByteArray()
	for side: int in 4:
		for i: int in TEXELS:
			bytes.append(floori(room_at(side, (i + 0.5 - TEXELS * 0.5) * TEXEL)))
	return Image.create_from_data(TEXELS, 4, false, Image.FORMAT_R8, bytes)
