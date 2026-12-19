class_name WaterPreview
extends Node3D
## Preview of the water tool: the river being drawn (center line and both water's edges of
## the computed river, so the bends and the width are visible before it is built) and a
## ring under the pointer. Lines are drawn over the terrain.

## Lift of the lines above the ground in m.
const LIFT := 0.8
const RING_SEGMENTS := 32

var _lines := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _mesh := ImmediateMesh.new()
var _ring_mesh := ImmediateMesh.new()
var _edge := MeshInstance3D.new()
var _edge_mesh := ImmediateMesh.new()


func _ready() -> void:
	name = "GewaesserVorschau"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 10
	for inst: MeshInstance3D in [_lines, _ring, _edge]:
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	_lines.mesh = _mesh
	_ring.mesh = _ring_mesh
	_edge.mesh = _edge_mesh


## Shows the river through [param line] (xz) with [param width]; width 0 hides it.
func show_river(f: HeightField, line: PackedVector2Array, width: float) -> void:
	_mesh.clear_surfaces()
	if width <= 0.0 or line.size() < 1:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for p: Vector2 in line:
		_cross(f, p, 3.0, NeonPalette.NEON_CYAN)
	var r := WaterBed.river(f, line, width, 1.0) if line.size() >= 2 else PackedFloat32Array()
	var n := r.size() / WaterSet.STRIDE
	for i: int in n - 1:
		var a := _river_pt(r, i)
		var b := _river_pt(r, i + 1)
		var side_a := _side(r, i, n) * r[i * WaterSet.STRIDE + 2] * 0.5
		var side_b := _side(r, i + 1, n) * r[(i + 1) * WaterSet.STRIDE + 2] * 0.5
		_seg(f, a, b, NeonPalette.WATER_SPARK)
		_seg(f, a + side_a, b + side_b, NeonPalette.NEON_CYAN)
		_seg(f, a - side_a, b - side_b, NeonPalette.NEON_CYAN)
	if n < 2:
		for i: int in line.size() - 1:
			_seg(f, line[i], line[i + 1], NeonPalette.NEON_CYAN)
	_mesh.surface_end()


## Ring under the pointer; for lakes larger and labelled by the level.
func show_cursor(f: HeightField, p: Vector2, on: bool, lake: bool, _rise: float) -> void:
	_ring_mesh.clear_surfaces()
	if not on:
		return
	var radius := 16.0 if lake else 5.0
	_ring_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i: int in RING_SEGMENTS + 1:
		var q := p + Vector2.from_angle(TAU * i / RING_SEGMENTS) * radius
		_ring_mesh.surface_set_color(NeonPalette.WATER_SPARK if lake else NeonPalette.NEON_CYAN)
		_ring_mesh.surface_add_vertex(Vector3(q.x, f.height_at(q.x, q.y) + LIFT, q.y))
	_ring_mesh.surface_end()


func _cross(f: HeightField, p: Vector2, s: float, c: Color) -> void:
	_seg(f, p - Vector2(s, 0), p + Vector2(s, 0), c)
	_seg(f, p - Vector2(0, s), p + Vector2(0, s), c)


func _seg(f: HeightField, a: Vector2, b: Vector2, c: Color) -> void:
	for q: Vector2 in [a, b]:
		_mesh.surface_set_color(c)
		_mesh.surface_add_vertex(Vector3(q.x, f.height_at(q.x, q.y) + LIFT, q.y))


static func _river_pt(r: PackedFloat32Array, i: int) -> Vector2:
	return Vector2(r[i * WaterSet.STRIDE], r[i * WaterSet.STRIDE + 1])


static func _side(r: PackedFloat32Array, i: int, n: int) -> Vector2:
	var d := (_river_pt(r, mini(i + 1, n - 1)) - _river_pt(r, maxi(i - 1, 0))).normalized()
	return Vector2(-d.y, d.x)


## Shows the line of a structure being drawn ([param closed] for a basin); empty hides it.
func show_line(f: HeightField, line: PackedVector2Array, closed: bool) -> void:
	_edge_mesh.clear_surfaces()
	if line.size() < 2:
		return
	_edge_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i: int in line.size() + (1 if closed and line.size() > 2 else 0):
		var q := line[i % line.size()]
		_edge_mesh.surface_set_color(NeonPalette.NEON_YELLOW)
		_edge_mesh.surface_add_vertex(Vector3(q.x, f.height_at(q.x, q.y) + LIFT, q.y))
	_edge_mesh.surface_end()
