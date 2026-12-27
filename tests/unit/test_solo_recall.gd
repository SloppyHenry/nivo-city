extends "res://tests/test_case.gd"
## Single player: the figure returns to the server's spot only when it is stuck out of reach.

var _spots: Array[Dictionary] = []


func _recall() -> SoloRecall:
	_spots = []
	return SoloRecall.new(func(s: Dictionary) -> void: _spots.append(s))


func test_a_stuck_figure_returns_once() -> void:
	var recall := _recall()
	for i: int in SoloRecall.PATIENCE:
		assert_eq(_spots.size(), 0)
		recall.refused({"x": 3.0}, 1000 + i * 100)
	assert_eq(_spots, [{"x": 3.0}] as Array[Dictionary])
	recall.refused({"x": 3.0}, 1000 + SoloRecall.PATIENCE * 100)
	assert_eq(_spots.size(), 1)


func test_short_refusals_move_nobody() -> void:
	var recall := _recall()
	for i: int in SoloRecall.PATIENCE * 3:
		recall.refused({}, i * 100 + (i / 5) * 1000)
	assert_eq(_spots.size(), 0)
