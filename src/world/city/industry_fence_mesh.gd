class_name IndustryFenceMesh
extends RefCounted
## Builds the mesh of the fence lines from [IndustryFence]: grating surface (semi-
## transparent, double-sided), posts and a glowing handrail. Height from
## [GroundHeight].

const RAIL := 0.08
## Glow of the handrail: as the tubes on the houses; stronger, it blinds whoever stands next to it.
const RAIL_ENERGY := 1.2
## Edge length (m) of a cell.
const CELL := 60.0


## The fence below [param parent], one mesh per cell: a single one reached over the whole city
## and so was drawn in every picture and in the shadow of every lamp.
static func add(
	parent: Node3D, node_name: String, lines: Array[PackedVector2Array], ground: GroundHeight
) -> void:
	var cells := build(lines, ground)
	for cell: Vector2i in cells:
		var part := MeshInstance3D.new()
		part.name = "%s_%d_%d" % [node_name, cell.x, cell.y]
		part.mesh = cells[cell]
		parent.add_child(part)


## Cell (of [constant CELL] m) -> [ArrayMesh] of the fence pieces that start in it.
static func build(lines: Array[PackedVector2Array], ground: GroundHeight) -> Dictionary:
	var tools := {}
	for line: PackedVector2Array in lines:
		var run := 0.0
		for i: int in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var ya := ground.height_at(a.x, a.y)
			var yb := ground.height_at(b.x, b.y)
			var st := _tools(tools, a)
			_quad(st[0], a, b, ya + 0.1, yb + 0.1, IndustryFence.HEIGHT - 0.2)
			var rail := IndustryFence.HEIGHT - RAIL
			_quad(st[2], a, b, ya + rail, yb + rail, RAIL)
			if i == 0 or run >= IndustryFence.POST_STEP:
				_post(st[1], a, ya)
				run = 0.0
			run += a.distance_to(b)
		var e := line[line.size() - 1]
		_post(_tools(tools, e)[1], e, ground.height_at(e.x, e.y))
	var mats: Array[Material] = [
		_mat(NeonPalette.METAL, 0.45, false),
		_mat(NeonPalette.METAL_DARK, 1.0, false),
		_mat(NeonPalette.NEON_ORANGE, 1.0, true)
	]
	var out := {}
	for cell: Vector2i in tools:
		var mesh := ArrayMesh.new()
		for k: int in mats.size():
			_commit(mesh, tools[cell][k], mats[k])
		out[cell] = mesh
	return out


## Surface tools (panel, posts, handrail) of the cell [param at] lies in.
static func _tools(cells: Dictionary, at: Vector2) -> Array[SurfaceTool]:
	var cell := Vector2i((at / CELL).floor())
	if not cells.has(cell):
		var made: Array[SurfaceTool] = []
		for k: int in 3:
			made.append(SurfaceTool.new())
			made[k].begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[cell] = made
	return cells[cell]


static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, ya: float, yb: float, h: float) -> void:
	var p0 := Vector3(a.x, ya, a.y)
	var p1 := Vector3(b.x, yb, b.y)
	var up := Vector3(0, h, 0)
	for v: Vector3 in [p0, p1, p1 + up, p0, p1 + up, p0 + up]:
		st.add_vertex(v)


## Post as a box without a bottom.
static func _post(st: SurfaceTool, c: Vector2, y: float) -> void:
	var s := IndustryFence.POST * 0.5
	var corners: Array[Vector2] = [
		c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, s), c + Vector2(-s, s)
	]
	for i: int in 4:
		_quad(st, corners[i], corners[(i + 1) % 4], y, y, IndustryFence.HEIGHT)


static func _commit(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	st.set_material(mat)
	st.commit(mesh)


static func _mat(c: Color, alpha: float, emit: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.7
	m.metallic = 0.5
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = RAIL_ENERGY
	return m
