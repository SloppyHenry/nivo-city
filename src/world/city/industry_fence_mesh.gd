class_name IndustryFenceMesh
extends RefCounted
## Builds the mesh of the fence lines from [IndustryFence]: grating surface (semi-
## transparent, double-sided), posts and a glowing handrail. Height from
## [GroundHeight].

const RAIL := 0.08


static func build(lines: Array[PackedVector2Array], ground: GroundHeight) -> ArrayMesh:
	var panel := SurfaceTool.new()
	var glow := SurfaceTool.new()
	var post := SurfaceTool.new()
	for st: SurfaceTool in [panel, glow, post]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: PackedVector2Array in lines:
		var run := 0.0
		for i: int in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var ya := ground.height_at(a.x, a.y)
			var yb := ground.height_at(b.x, b.y)
			_quad(panel, a, b, ya + 0.1, yb + 0.1, IndustryFence.HEIGHT - 0.2)
			_quad(
				glow, a, b, ya + IndustryFence.HEIGHT - RAIL, yb + IndustryFence.HEIGHT - RAIL, RAIL
			)
			if i == 0 or run >= IndustryFence.POST_STEP:
				_post(post, a, ya)
				run = 0.0
			run += a.distance_to(b)
		var e := line[line.size() - 1]
		_post(post, e, ground.height_at(e.x, e.y))
	var mesh := ArrayMesh.new()
	_commit(mesh, panel, _mat(NeonPalette.METAL, 0.45, false))
	_commit(mesh, post, _mat(NeonPalette.METAL_DARK, 1.0, false))
	_commit(mesh, glow, _mat(NeonPalette.NEON_ORANGE, 1.0, true))
	return mesh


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
		m.emission_energy_multiplier = NeonPalette.GLOW_ENERGY_DEFAULT
	return m
