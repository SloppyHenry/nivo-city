class_name TerrainStages
extends RefCounted
## Mesh of a terrain tile with only the triangles that can be seen: even ground of one color
## becomes a few large ones, and further away the renderer takes coarser stages whose error
## stays below one pixel. The points stay the same, so all stages share them.

const NATIVE := &"TerrainViewsNative"
## Per stage: the ground may lie this far below and above its points (m), color and normal may
## differ by this much, in blocks larger than this (m). The streets lie
## [constant TerrainMesh.SINK] above the ground, so it must not rise much at any distance.
const LIMITS: Array[Vector4] = [
	Vector4(0.01, 0.01, 0.01, 0.0),
	Vector4(0.06, 0.04, 0.02, 0.0),
	Vector4(0.25, 0.08, 0.03, 0.0),
	Vector4(1.0, 0.12, 0.04, 2.0),
	Vector4(3.0, 0.12, 0.05, 4.0),
]


## Mesh of the grid [param arrays] without the [param rooms] ([method HouseGroundRooms.in_box])
## it reaches into; with an opening for stairs in it the grid stays as it is. Far stages keep the
## ground of the rooms: from there the house hides it.
static func mesh(arrays: Array, rooms: Array = []) -> ArrayMesh:
	var out := ArrayMesh.new()
	var whole: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cut := GroundOpenings.cut(arrays)
	var stages: Array = []
	if (cut[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == whole.size():
		stages = _stages(arrays)
	if stages.is_empty():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, HouseGroundRooms.cut(cut, rooms))
		return out
	arrays[Mesh.ARRAY_INDEX] = stages[0]
	var far := {}
	var last: int = (stages[0] as PackedInt32Array).size()
	for i: int in range(1, stages.size()):
		var index: PackedInt32Array = stages[i]
		if index.size() < last * 0.8:
			far[LIMITS[i].x] = index
			last = index.size()
	var open := HouseGroundRooms.cut(arrays, rooms)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, open, [], far)
	return out


static func _stages(arrays: Array) -> Array:
	if not ClassDB.class_has_method(NATIVE, &"thin"):
		return []
	return ClassDB.class_call_static(
		NATIVE,
		&"thin",
		arrays[Mesh.ARRAY_VERTEX],
		arrays[Mesh.ARRAY_NORMAL],
		arrays[Mesh.ARRAY_COLOR],
		PackedVector4Array(LIMITS)
	)
