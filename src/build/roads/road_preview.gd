class_name RoadPreview
extends Node3D
## Preview while dragging: the street as a real mesh (semi-transparent, valid cyan, invalid red)
## and the houses, trees and props that make way as red bodies. One mesh per kind.

const HEIGHT := 14.0
const SMALL := 1.2
const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)
const BLOCK := Color(NeonPalette.SIGNAL_RED, 0.55)
const GUIDE := Color(NeonPalette.NEON_YELLOW, 0.85)
const GUIDE_Y := 0.65
const GUIDE_W := 0.35

var _ghost := RoadProvisional.new()
var _blocks := MeshInstance3D.new()
var _guides := MeshInstance3D.new()


func _ready() -> void:
	add_child(_ghost)
	_blocks.name = "Weichend"
	_blocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blocks)
	_guides.name = "Hilfslinien"
	_guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_guides)


## Shows [lines] ({"line","cls","ys"}) and the obstacles [found] (from [RoadBlockers.find]).
func show_lines(lines: Array, valid: bool, ground: GroundHeight, found: Dictionary) -> void:
	_ghost.show_polys(lines, {}, ground, VALID if valid else INVALID)
	_show_blocks(found)


## Shows glowing dashed Neon guide lines (snap extension/perpendicular & curve tangents).
func show_guides(segments: Array) -> void:
	if segments.is_empty():
		_guides.mesh = null
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg: Array in segments:
		_add_dashed_ribbon(st, seg[0] as Vector2, seg[1] as Vector2)
	_guides.mesh = st.commit()
	_guides.material_override = RoadProvisional._ghost_material(GUIDE)


func clear() -> void:
	_ghost.clear()
	_blocks.mesh = null
	_guides.mesh = null


static func _add_dashed_ribbon(st: SurfaceTool, a: Vector2, b: Vector2) -> void:
	var v := b - a
	var total := v.length()
	if total < 0.5:
		return
	var dir := v / total
	var side := Vector2(-dir.y, dir.x) * (GUIDE_W * 0.5)
	var d := 0.0
	while d < total:
		var d1 := minf(d + 3.0, total)
		var p0 := a + dir * d
		var p1 := a + dir * d1
		var v0 := Vector3(p0.x - side.x, GUIDE_Y, p0.y - side.y)
		var v1 := Vector3(p0.x + side.x, GUIDE_Y, p0.y + side.y)
		var v2 := Vector3(p1.x + side.x, GUIDE_Y, p1.y + side.y)
		var v3 := Vector3(p1.x - side.x, GUIDE_Y, p1.y - side.y)
		st.add_vertex(v0)
		st.add_vertex(v1)
		st.add_vertex(v2)
		st.add_vertex(v0)
		st.add_vertex(v2)
		st.add_vertex(v3)
		d += 5.5


func _show_blocks(found: Dictionary) -> void:
	var polys: Array[PackedVector2Array] = []
	for p: GlbPlacement in found.get("houses", []):
		polys.append(p.footprint if not p.footprint.is_empty() else _square(_xz(p)))
	for p: GlbPlacement in found.get("kit", []):
		polys.append(_square(_xz(p)))
	if polys.is_empty():
		_blocks.mesh = null
		return
	_blocks.mesh = prisms(polys)
	_blocks.material_override = RoadProvisional._ghost_material(BLOCK)


static func _xz(p: GlbPlacement) -> Vector2:
	return Vector2(p.transform.origin.x, p.transform.origin.z)


static func _square(c: Vector2) -> PackedVector2Array:
	return PackedVector2Array(
		[
			c + Vector2(-SMALL, -SMALL),
			c + Vector2(SMALL, -SMALL),
			c + Vector2(SMALL, SMALL),
			c + Vector2(-SMALL, SMALL)
		]
	)


## One mesh of prisms (roof and walls) over the outlines [polys].
static func prisms(polys: Array[PackedVector2Array]) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for poly: PackedVector2Array in polys:
		var base := v.size()
		for q: Vector2 in poly:
			v.append(Vector3(q.x, 0.2, q.y))
		for q: Vector2 in poly:
			v.append(Vector3(q.x, HEIGHT, q.y))
		var n := poly.size()
		for i: int in n:
			var j := (i + 1) % n
			idx.append_array(
				[base + i, base + j, base + n + j, base + i, base + n + j, base + n + i]
			)
		for t: int in Geometry2D.triangulate_polygon(poly):
			idx.append(base + n + t)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
