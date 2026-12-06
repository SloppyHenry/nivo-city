extends "res://tests/test_case.gd"
## Right of way at nodes without traffic lights: crossing turn paths exclude each other.


func _link(src: int, target: int, a: Vector2, b: Vector2) -> LaneNet.Piece:
	var p := LaneNet.Piece.new()
	p.kind = LaneNet.Kind.LINK
	p.src = src
	p.next = PackedInt32Array([target])
	p.points = PackedVector3Array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)])
	return p


func test_crossing_rules() -> void:
	var ns := _link(1, 10, Vector2(0, -10), Vector2(0, 10))
	var we := _link(2, 11, Vector2(-10, 0), Vector2(10, 0))
	var same_src := _link(1, 12, Vector2(0, -10), Vector2(10, 0))
	var same_target := _link(3, 10, Vector2(5, -10), Vector2(5, -9))
	var apart := _link(4, 13, Vector2(20, 20), Vector2(30, 30))
	assert_true(JunctionGate.crosses(ns, we), "Linien schneiden sich")
	assert_false(JunctionGate.crosses(ns, same_src), "gleiche Herkunft: Vordermann regelt")
	assert_true(JunctionGate.crosses(ns, same_target), "gleiche Zielspur")
	assert_false(JunctionGate.crosses(ns, apart), "getrennte Wege")


func test_first_come_first_served() -> void:
	var gate := JunctionGate.new()
	gate.conflicts = {0: PackedInt32Array([1]), 1: PackedInt32Array([0])}
	assert_true(gate.try_enter(0, 7, 0), "erstes Auto fährt")
	assert_false(gate.try_enter(1, 8, 100), "kreuzendes Auto wartet")
	assert_true(gate.try_enter(0, 9, 100), "gleicher Weg hinterher frei")
	gate.leave(0, 7)
	gate.leave_all(9)
	assert_true(gate.try_enter(1, 8, 200), "nach Freigabe frei")


func test_stale_hold_expires() -> void:
	var gate := JunctionGate.new()
	gate.conflicts = {0: PackedInt32Array([1]), 1: PackedInt32Array([0])}
	gate.try_enter(0, 7, 0)
	assert_true(
		gate.try_enter(1, 8, JunctionGate.HOLD_MAX_MS + 1), "vergessene Reservierung verfällt"
	)
