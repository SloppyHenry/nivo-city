extends "res://tests/test_case.gd"
## The figure that lifts, rides and the wind turbine look after goes away while driving.


func test_a_freed_figure_reads_as_none() -> void:
	var before := InteriorHoist.figure
	var node := Node3D.new()
	InteriorHoist.figure = node
	assert_true(InteriorHoist.figure == node, "kept while it lives")
	node.free()
	var seen: Node3D = InteriorHoist.figure
	assert_true(seen == null, "none afterwards")
	assert_true(InteriorHoist.figure as AvatarController == null, "and the cast is safe")
	InteriorHoist.figure = before
