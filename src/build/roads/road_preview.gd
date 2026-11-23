class_name RoadPreview
extends Node3D
## Vorschau beim Ziehen: die Straße als echtes Mesh (halbtransparent, gültig cyan, ungültig rot)
## und die weichenden Häuser, Bäume und Props als rote Körper. Alles ein Mesh je Art.

const HEIGHT := 14.0
const SMALL := 1.2
const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)
const BLOCK := Color(NeonPalette.SIGNAL_RED, 0.55)

var _ghost := RoadProvisional.new()
var _blocks := MeshInstance3D.new()


func _ready() -> void:
	add_child(_ghost)
	_blocks.name = "Weichend"
	_blocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blocks)


## Zeigt [lines] ({"line","cls","ys"}) und die Hindernisse [found] (aus [RoadBlockers.find]).
func show_lines(lines: Array, valid: bool, ground: GroundHeight, found: Dictionary) -> void:
	_ghost.show_polys(lines, {}, ground, VALID if valid else INVALID)
	_show_blocks(found)


func clear() -> void:
	_ghost.clear()
	_blocks.mesh = null


func _show_blocks(found: Dictionary) -> void:
	var polys: Array[PackedVector2Array] = []
	for p: GlbPlacement in found.get("houses", []):
		polys.append(p.footprint if not p.footprint.is_empty() else _square(_xz(p)))
	for p: GlbPlacement in found.get("kit", []):
		polys.append(_square(_xz(p)))
	if polys.is_empty():
		_blocks.mesh = null
		return
	_blocks.mesh = _prisms(polys)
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


## Ein Mesh aus Prismen (Dach und Wände) über den Umrissen [polys].
static func _prisms(polys: Array[PackedVector2Array]) -> ArrayMesh:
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
