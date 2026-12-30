class_name UnderwaterReef
extends Node3D
## Glowing plants and corals under water: small groups in one neon colour with a second one
## mixed in, fixed by position ([UnderwaterScatter]). The soft light around a group is a patch of
## colour in the look ([member pools]), not a light source.

enum Form { BLADE, LEAF, CORAL }

## Edge of a group's cell (m); one group at most per cell.
const CELL := 8.0
const SHARE := 0.42
const SHARE_SIMPLE := 0.25
## Water shallower than this has no group (m).
const MIN_DEPTH := 1.0
## Patches of light in the look (length of its uniform arrays).
const MAX_POOLS := 12
const POOL_RADIUS := 1.7
const GLOWS: Array[Color] = [NeonPalette.NEON_CYAN, NeonPalette.NEON_PINK, NeonPalette.NEON_VIOLET]
## Height of a clump's mesh as the plant shader expects it (m).
const MESH_HEIGHT := 1.2

## Nearest groups: middle (x, y, z) and radius; colour (linear). Always [constant MAX_POOLS] long.
var pools := PackedVector4Array()
var pool_colors := PackedVector4Array()
var pool_count := 0
var _forms: Array[MultiMeshInstance3D] = []


## Clumps of the group in [param cell]: x, z, turn, size; empty for most cells.
static func clumps(cell: Vector2i, full: bool) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if UnderwaterScatter.hash01(cell, 21) >= (SHARE if full else SHARE_SIMPLE):
		return out
	var mid := Vector2(cell) + Vector2(0.25, 0.25)
	mid += Vector2(UnderwaterScatter.hash01(cell, 22), UnderwaterScatter.hash01(cell, 23)) * 0.5
	mid *= CELL
	var turn := UnderwaterScatter.hash01(cell, 24) * TAU
	for i: int in 3 + floori(UnderwaterScatter.hash01(cell, 25) * 3.0):
		var at := mid + Vector2.from_angle(turn + i * 2.4) * 0.55 * sqrt(float(i))
		out.append(Vector4(at.x, at.y, turn + i * 1.9, 0.75 + 0.5 * fposmod(turn + i * 0.37, 1.0)))
	return out


## Colour of clump [param i]: the group's own, every third one the next in the row.
static func glow_of(cell: Vector2i, i: int) -> Color:
	var own := floori(UnderwaterScatter.hash01(cell, 26) * GLOWS.size())
	return GLOWS[(own + (1 if i % 3 == 2 else 0)) % GLOWS.size()]


func setup(blade: Mesh, leaf: Mesh, sway: Shader) -> void:
	var spreads := {
		Form.BLADE: Vector2(0.42, 0.8), Form.LEAF: Vector2(1.8, 0.45), Form.CORAL: Vector2(0.6, 0.5)
	}
	var meshes := {Form.BLADE: blade, Form.LEAF: leaf, Form.CORAL: coral_mesh()}
	for form: int in Form.values():
		var m := ShaderMaterial.new()
		m.shader = sway
		m.set_shader_parameter(&"spread", spreads[form])
		m.set_shader_parameter(&"sway", 0.0 if form == Form.CORAL else 0.12)
		m.set_shader_parameter(&"color", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.2))
		m.set_shader_parameter(&"tip", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.35))
		_forms.append(_make(meshes[form], m))


func rebuild(center: Vector2, radius: float, full: bool) -> void:
	var spots := PackedVector2Array()
	var found: Array[Dictionary] = []
	var reach := ceili(radius / CELL)
	var home := Vector2i((center / CELL).floor())
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var cell := home + Vector2i(dx, dz)
			var list := clumps(cell, full)
			for i: int in list.size():
				spots.append(Vector2(list[i].x, list[i].y))
				found.append({"cell": cell, "i": i, "at": list[i]})
	_fill(found, WaterQuery.at_many(spots), center)


func _fill(found: Array[Dictionary], water: PackedFloat32Array, center: Vector2) -> void:
	var places: Array[Array] = [[], [], []]
	var groups: Array[Dictionary] = []
	for n: int in found.size():
		var w := WaterSample.from_packed(water, n * WaterQuery.STRIDE)
		if not w.wet() or w.depth < MIN_DEPTH:
			continue
		var at: Vector4 = found[n].at
		var cell: Vector2i = found[n].cell
		var i: int = found[n].i
		var pos := Vector3(at.x, w.bed, at.y)
		var glow := glow_of(cell, i).srgb_to_linear()
		var form := floori(UnderwaterScatter.hash01(cell, 30 + i) * Form.size())
		var turned := Basis(Vector3.UP, at.z).scaled(Vector3.ONE * at.w)
		places[form].append([Transform3D(turned, pos), glow])
		if groups.is_empty() or groups[-1].cell != cell:
			groups.append({"cell": cell, "pos": pos, "glow": glow})
	for form: int in places.size():
		var mm := _forms[form].multimesh
		mm.instance_count = places[form].size()
		for i: int in places[form].size():
			mm.set_instance_transform(i, places[form][i][0])
			mm.set_instance_custom_data(i, places[form][i][1])
	_set_pools(groups, center)


func _set_pools(groups: Array[Dictionary], center: Vector2) -> void:
	var dist := func(g: Dictionary) -> float: return Vector2(g.pos.x, g.pos.z).distance_to(center)
	groups.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return dist.call(a) < dist.call(b)
	)
	pool_count = mini(groups.size(), MAX_POOLS)
	pools.resize(MAX_POOLS)
	pool_colors.resize(MAX_POOLS)
	for i: int in pool_count:
		var p: Vector3 = groups[i].pos
		var c: Color = groups[i].glow
		pools[i] = Vector4(p.x, p.y + 0.3, p.z, POOL_RADIUS)
		pool_colors[i] = Vector4(c.r, c.g, c.b, 1.0)


func _make(mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(node)
	return node


## Tube coral: seven five-sided tubes leaning outwards from one foot, open tops as flat caps.
static func coral_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: int in 7:
		var out := Vector3.ZERO if t == 0 else Vector3.RIGHT.rotated(Vector3.UP, t * TAU / 6.0)
		var foot := out * 0.12
		var top := out * (0.34 + 0.06 * (t % 3))
		top.y = MESH_HEIGHT * (1.0 if t == 0 else 0.6 + 0.12 * (t % 4))
		for k: int in 5:
			var a := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 5.0)
			var b := Vector3.RIGHT.rotated(Vector3.UP, (k + 1) * TAU / 5.0)
			var quad := [foot + a * 0.07, foot + b * 0.07, top + b * 0.11, top + a * 0.11]
			for v: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(quad[v])
			for v: Vector3 in [top, quad[2], quad[3]]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()
