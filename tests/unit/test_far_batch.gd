extends "res://tests/test_case.gd"
## Tests für FarBatchNode: grobe Viertel, Fern-Beginn und Sichtende (E1 T3.2).

## Blockabstand der Testkarte in Metern.
const SPACING: float = 44.0
## Meter je grobem Viertel: 8 Blockfächer.
const CELL: float = SPACING * FarBatchNode.CELLS


## Ein Fern-Batch aus [points] mit Würfel-Mesh.
func _batch(points: Array[Vector3], begin_m: float = 20.0) -> FarBatchNode:
	var transforms: Array[Transform3D] = []
	for p: Vector3 in points:
		transforms.append(Transform3D(Basis.IDENTITY, p))
	return FarBatchNode.build(
		"Far", BoxMesh.new(), transforms, SPACING, begin_m, QuarterBatchNode.ROLE_MID
	)


## Punkte desselben groben Viertels landen in einem Kind mit allen Instanzen.
func test_same_cell_keeps_one_batch() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(10.0, 0.0, 10.0)])
	assert_eq(node.get_child_count(), 1, "Ein grobes Viertel ergibt ein Kind")
	assert_eq(node.get_child(0).multimesh.instance_count, 2, "Beide Instanzen drin")


## Fern-Beginn sitzt auf jedem Kind; Sichtende folgt der Mittel-Spalte.
func test_begin_and_end_on_children() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(CELL * 2.0, 0.0, 0.0)], 55.0)
	var stage: int = Settings.data.graphics.view_distance
	var mid: float = ViewRanges.MID_END[stage]
	for child: Node in node.get_children():
		var inst := child as MultiMeshInstance3D
		assert_eq(inst.visibility_range_begin, 55.0, "Beginn = fern_ab_m")
		assert_eq(inst.visibility_range_end, mid, "Ende = Mittel-Spalte der Stufe")


## end_override kappt das Sichtende (Kleinkram endet bei 30 m, T3.3).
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
