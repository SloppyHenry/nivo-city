class_name RoomOccluder
extends OccluderInstance3D
## The walls and floors of the storey the figure is on, as an occluder: from inside one sees the
## city through windows and doors only, so nothing behind the walls has to be drawn. Panes and
## the ways through doors stay open; small parts hide next to nothing and are left out.

## Triangles smaller than this (m²) are left out.
const LEAST := 0.15
## Rust side; missing without the native library.
const NATIVE := &"HouseCoreNative"


## Corners of the walls in the lists [param solid] of [method InteriorMesh.surfaces], open at the
## catalog doors [param doors]. Runs in the loader thread.
static func walls(solid: Array, doors: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not ClassDB.class_exists(NATIVE):
		return out
	for surfs: Array in solid:
		for surf: Array in surfs:
			if hides(surf[1]):
				out.append_array(_large(surf[0]))
	return _without_doors(out, doors)


## Whether nothing can be seen through [param mat]. Window lights turn to glass indoors.
static func hides(mat: Material) -> bool:
	if mat == null:
		return true
	var base := mat as BaseMaterial3D
	return (
		base != null
		and base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and not base.resource_name.contains(InteriorLook.WINDOW_LIGHT)
	)


## Corners of the large triangles of the built-in wall [param piece] at all places [param xfs].
static func of_piece(piece: InteriorPiece, xfs: Array[Transform3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	if piece.near == null or not ClassDB.class_exists(NATIVE):
		return out
	var own := PackedVector3Array()
	for s: int in piece.near.get_surface_count():
		own.append_array(_large(piece.near.surface_get_arrays(s)))
	for xf: Transform3D in xfs:
		out.append_array(xf * own)
	return out


## Occluder of the walls [param corners] below [param parent].
static func hang(corners: PackedVector3Array, parent: Node3D) -> RoomOccluder:
	var node := RoomOccluder.new()
	node.name = "Verdecker"
	if not corners.is_empty():
		var shape := ArrayOccluder3D.new()
		shape.set_arrays(corners, PackedInt32Array(range(corners.size())))
		node.occluder = shape
	parent.add_child(node)
	return node


static func _large(arrays: Array) -> PackedVector3Array:
	var index := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	return ClassDB.class_call_static(NATIVE, &"large", arrays[Mesh.ARRAY_VERTEX], index, LEAST)


static func _without_doors(corners: PackedVector3Array, doors: Array) -> PackedVector3Array:
	if doors.is_empty():
		return corners
	var out := PackedVector3Array()
	for t: int in range(0, corners.size() - 2, 3):
		var mid := (corners[t] + corners[t + 1] + corners[t + 2]) / 3.0
		if not InteriorCollision.in_passage(mid, doors):
			out.append_array(corners.slice(t, t + 3))
	return out
