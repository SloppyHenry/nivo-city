extends "res://tests/test_case.gd"
## Tests for FarBatchNode: coarse quarters, far start and view end.

## Block spacing of the test map in meters.
const SPACING: float = 44.0
## Meters per coarse quarter: 8 block cells.
const CELL: float = SPACING * FarBatchNode.CELLS


## A far batch from [points] with a cube mesh.
func _batch(points: Array[Vector3], begin_m: float = 20.0) -> FarBatchNode:
	var transforms: Array[Transform3D] = []
	for p: Vector3 in points:
		transforms.append(Transform3D(Basis.IDENTITY, p))
	return FarBatchNode.build(
		"Far", BoxMesh.new(), transforms, SPACING, begin_m, QuarterBatchNode.ROLE_MID
	)


## Points of the same coarse quarter end up in one child with all instances.
func test_same_cell_keeps_one_batch() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(10.0, 0.0, 10.0)])
	assert_eq(node.get_child_count(), 1, "Ein grobes Viertel ergibt ein Kind")
	assert_eq(node.get_child(0).multimesh.instance_count, 2, "Beide Instanzen drin")


## The far start sits on every child; the view end follows the medium column.
func test_begin_and_end_on_children() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(CELL * 2.0, 0.0, 0.0)], 55.0)
	var stage: int = Settings.data.graphics.view_distance
	var mid: float = ViewRanges.MID_END[stage]
	for child: Node in node.get_children():
		var inst := child as MultiMeshInstance3D
		assert_eq(inst.visibility_range_begin, 55.0, "Beginn = fern_ab_m")
		assert_eq(inst.visibility_range_end, mid, "Ende = Mittel-Spalte der Stufe")


## end_override caps the view end (small clutter ends at 30 m).
func test_end_override_caps() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0)])
	node.end_override = 30.0
	var stage: int = Settings.data.graphics.view_distance
	var mid: float = ViewRanges.MID_END[stage]
	assert_eq(
		FarBatchNode.end_for(QuarterBatchNode.ROLE_MID, 30.0),
		minf(mid, 30.0),
		"min(Mittel-Spalte, Override)"
	)
