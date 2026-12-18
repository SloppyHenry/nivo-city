class_name ViewLines
extends RefCounted
## Flat colored ribbons over the streets for the street views (slope, traffic load):
## collect pieces with [method piece], then [method mesh] gives one [ArrayMesh].

## Lift over the street points in m (above asphalt and markings).
const LIFT := 0.6
## Opacity of the pieces hidden behind the terrain.
const HIDDEN_ALPHA := 0.4

var _verts := PackedVector3Array()
var _colors := PackedColorArray()


## Ribbon from [param a] to [param b] with [param width] m in [param color].
func piece(a: Vector3, b: Vector3, color: Color, width: float) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length() < 0.01:
		return
	var n := d.normalized().orthogonal() * width * 0.5
	var side := Vector3(n.x, 0.0, n.y)
	var up := Vector3(0.0, LIFT, 0.0)
	var quad := [a + up - side, a + up + side, b + up + side, b + up - side]
	for k: int in [0, 1, 2, 0, 2, 3]:
		_verts.append(quad[k])
		_colors.append(color)


## Every piece of [param pts] in one color.
func polyline(pts: Array[Vector3], color: Color, width: float) -> void:
	for j: int in pts.size() - 1:
		piece(pts[j], pts[j + 1], color, width)


func is_empty() -> bool:
	return _verts.is_empty()


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if _verts.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _colors
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Unshaded vertex color material over the terrain overlay; a second pass draws the pieces
## hidden behind hills or under the ground at reduced opacity (inverted depth test).
static func material() -> StandardMaterial3D:
	var mat := _flat()
	mat.render_priority = 2
	var hidden := _flat()
	hidden.render_priority = 2
	hidden.depth_test = BaseMaterial3D.DEPTH_TEST_INVERTED
	hidden.no_depth_test = false
	hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hidden.albedo_color = Color(1.0, 1.0, 1.0, HIDDEN_ALPHA)
	mat.next_pass = hidden
	return mat


static func _flat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## Slope view: every street piece by its grade share of the class limit.
static func grades(plan: StreetPlanData) -> ViewLines:
	var out := ViewLines.new()
	if plan == null:
		return out
	for r: StreetPlanData.Poly in plan.roads:
		if r.cls < 0:
			continue
		var limit: float = plan.max_grade[clampi(r.cls, 0, plan.max_grade.size() - 1)]
		for j: int in r.points.size() - 1:
			var a := r.points[j]
			var b := r.points[j + 1]
			var run := Vector2(b.x - a.x, b.z - a.z).length()
			var share := absf(b.y - a.y) / maxf(run, 0.01) / maxf(limit, 0.001)
			var over := share > ViewCatalog.STREET_SHARE[1] + 1e-3
			out.piece(a, b, ViewCatalog.street_color(share), 8.0 if over else 5.0)
	return out


## Traffic view: every graph edge by its load ([TrafficProbe]); -1 = no cars seen.
static func loads(graph: StreetGraph, load: PackedFloat32Array) -> ViewLines:
	var out := ViewLines.new()
	if graph == null:
		return out
	for i: int in graph.edges.size():
		var v := load[i] if i < load.size() else -1.0
		var jam := v >= ViewCatalog.LOAD_STEPS[2]
		out.polyline(graph.edges[i].points, ViewCatalog.load_color(v), 8.0 if jam else 5.0)
	return out
