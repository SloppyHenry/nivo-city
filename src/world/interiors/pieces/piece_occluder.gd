class_name PieceOccluder
extends OccluderInstance3D
## A closed piece of furniture as large as a wall or a ceiling hides what is behind it: the panels
## of a control room stand in front of its windows, so [RoomOccluder] alone leaves the city behind
## them open. The triangles come from [PieceHides]; glass is not part of them.

## Height and width (m) from which a piece stands like a wall …
const HEIGHT := 1.6
const WIDTH := 0.9
## … and width and depth (m) from which it belongs to the building, as a ceiling or a bent wall.
const BUILT_IN := 3.0
## So much of the side it shows is closed at least. Open shelves and frames are left out: the
## renderer looks at the occluders coarsely and would lose what is seen through narrow gaps.
const CLOSED := 0.75
## The side is looked at in so many places each way.
const GRID := 24
## Off this much (m) before the piece itself is no longer drawn.
const MARGIN := 4.0

var _middle := Vector3.ZERO
var _until := INF


## Corners of the large triangles of [param piece], none if it is too small or too open. For the
## tool that writes [PieceHides].
static func corners(piece: InteriorPiece) -> PackedVector3Array:
	var out := PackedVector3Array()
	var size := piece.box.size
	var built_in := minf(size.x, size.z) >= BUILT_IN
	var wall := size.y >= HEIGHT and maxf(size.x, size.z) >= WIDTH
	if (
		piece.near == null
		or not (wall or built_in)
		or not ClassDB.class_exists(RoomOccluder.NATIVE)
	):
		return out
	for s: int in piece.near.get_surface_count():
		out.append_array(RoomOccluder.large(piece.near.surface_get_arrays(s)))
	var side := Vector3.AXIS_X if size.z > size.x else Vector3.AXIS_Z
	if built_in or _closed(out, piece.box, side) >= CLOSED:
		return out
	return PackedVector3Array()


## Share of the side of [param box] seen along [param axis] that the triangles close; what lies
## behind each other counts once.
static func _closed(triangles: PackedVector3Array, box: AABB, axis: Vector3.Axis) -> float:
	var flat := PackedVector2Array()
	for corner: Vector3 in triangles:
		flat.append(_seen(corner, axis))
	var from := _seen(box.position, axis)
	var step := _seen(box.size, axis) / GRID
	var hit := 0
	for cell: int in GRID * GRID:
		var at := from + step * (Vector2(cell % GRID, cell / GRID) + Vector2(0.5, 0.5))
		for i: int in range(0, flat.size() - 2, 3):
			if Geometry2D.point_is_inside_triangle(at, flat[i], flat[i + 1], flat[i + 2]):
				hit += 1
				break
	return float(hit) / (GRID * GRID)


static func _seen(p: Vector3, axis: Vector3.Axis) -> Vector2:
	return Vector2(p.z if axis == Vector3.AXIS_X else p.x, p.y)


## One occluder per place in [param xfs] below [param parent] with the [param hidden] corners of
## a piece with bounds [param box]; it is drawn up to [param until] m from the middle of them all.
static func hang(
	hidden: PackedVector3Array, box: AABB, xfs: Array[Transform3D], until: float, parent: Node3D
) -> Array[PieceOccluder]:
	var out: Array[PieceOccluder] = []
	if hidden.is_empty():
		return out
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(hidden, PackedInt32Array(range(hidden.size())))
	var all := xfs[0] * box
	for xf: Transform3D in xfs:
		all = all.merge(xf * box)
	for xf: Transform3D in xfs:
		var node := PieceOccluder.new()
		node.occluder = shape
		node.transform = xf
		node._middle = all.get_center()
		node._until = until - MARGIN
		parent.add_child(node)
		out.append(node)
	return out


## Hides something only while the piece is drawn, seen from [param eye] (as its parent sees it).
func look(eye: Vector3) -> void:
	visible = eye.distance_to(_middle) < _until
