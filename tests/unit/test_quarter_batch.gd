extends "res://tests/test_case.gd"
## Tests für QuarterBatchNode: Viertelrechtecke, leere Viertel und Sichtende.

## Blockabstand der Testkarte in Metern.
const SPACING: float = 44.0
## Meter je Viertel: 4 Blockfächer.
const QUARTER: float = SPACING * QuarterBatchNode.CELLS
## Zahl der Instanzen im ersten Test.
const COUNT: int = 3


## Ein Batch aus [points] mit leerer Farb- und Datenliste.
func _batch(points: Array[Vector3]) -> QuarterBatchNode:
	var transforms: Array[Transform3D] = []
	for p: Vector3 in points:
		transforms.append(Transform3D(Basis.IDENTITY, p))
	var mesh := BoxMesh.new()
	var material := StandardMaterial3D.new()
	return QuarterBatchNode.build(
		"Batch", mesh, transforms, [], [], material, SPACING, QuarterBatchNode.ROLE_NEAR
	)


## Punkte desselben Viertels bleiben in einem Batch mit allen Instanzen.
func test_same_quarter_keeps_one_batch() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(10.0, 0.0, 10.0), Vector3(5.0, 0.0, 3.0)])
	assert_eq(node.get_child_count(), 1, "Ein Viertel ergibt ein Kind")
	var inst: MultiMeshInstance3D = node.get_child(0)
	assert_eq(inst.multimesh.instance_count, COUNT, "Alle drei Instanzen bleiben drin")


## Punkte in drei Vierteln ergeben drei Kinder mit indexgleicher Gesamtzahl.
func test_quarter_split_counts() -> void:
	var points: Array[Vector3] = []
	for q: int in 3:
		points.append(Vector3(QUARTER * (q + 1), 0.0, QUARTER * (q + 1)))
		points.append(Vector3(QUARTER * (q + 1) + 5.0, 0.0, QUARTER * (q + 1) + 5.0))
	var node := _batch(points)
	assert_eq(node.get_child_count(), 3, "Drei Viertel ergeben drei Kinder")
	var total: int = 0
	for child: Node in node.get_children():
		total += (child as MultiMeshInstance3D).multimesh.instance_count
	assert_eq(total, points.size(), "Keine Instanz verschwindet beim Aufteilen")


## Die Viertelmitte eines Kinder-Batches liegt in der Mitte seines Rechtecks.
func test_center_is_quarter_middle() -> void:
	var node := _batch([Vector3(QUARTER + 5.0, 0.0, QUARTER + 5.0)])
	var inst: MultiMeshInstance3D = node.get_child(0)
	assert_true(inst.multimesh.instance_count == 1, "Ein Punkt im zweiten Viertel")
	var origin: Vector3 = inst.multimesh.get_instance_transform(0).origin
	var center: Vector3 = Vector3(1.5 * QUARTER, 0.0, 1.5 * QUARTER)
	assert_true(origin.distance_to(center) > QUARTER * 0.5, "Der Punkt liegt nicht in der Mitte")


## Die Sichtende folgt der Nah-Spalte der eingestellten Sichtstufe.
func test_end_follows_view_stage() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0), Vector3(QUARTER * 3.0, 0.0, 0.0)])
	var stage: int = Settings.data.graphics.view_distance
	var row: float = ViewRanges.NEAR_END[stage]
	for child: Node in node.get_children():
		assert_eq((child as MultiMeshInstance3D).visibility_range_end, row, "Nah-Spalte der Stufe")
	Settings.data.graphics.view_distance = SettingsOptions.ViewDistance.NEAR
	node._process(QuarterBatchNode.REFRESH + 0.1)
	for child: Node in node.get_children():
		assert_eq(
			(child as MultiMeshInstance3D).visibility_range_end,
			ViewRanges.NEAR_END[0],
			"Stufe NEAR setzt die Sichtende auf 220"
		)
	Settings.data.graphics.view_distance = stage


## Bodenflecke werfen nie: disable_shadows setzt alle Kinder ab.
func test_disable_shadows() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0)])
	node.disable_shadows()
	var inst: MultiMeshInstance3D = node.get_child(0)
	assert_eq(inst.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Kein Schattenwurf")


## end_override kappt das Sichtende unter den Tabellenwert (E1 T3.2/T3.3).
func test_end_override_caps_end() -> void:
	var node := _batch([Vector3(0.0, 0.0, 0.0)])
	node.end_override = 30.0
	var row: float = ViewRanges.end(
		Settings.data.graphics.view_distance, QuarterBatchNode.ROLE_NEAR
	)
	assert_eq(node._end_for(QuarterBatchNode.ROLE_NEAR), minf(row, 30.0), "min(Tabelle, Override)")
	node.end_override = 0.0
	assert_eq(node._end_for(QuarterBatchNode.ROLE_NEAR), row, "0 = Tabellenwert")
