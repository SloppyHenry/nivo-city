extends "res://tests/test_case.gd"
## [StepQueue]: order, background steps, repeated steps, finishing and dropping.

var _seen: Array[String] = []


func before_each() -> void:
	_seen = []


func _queue() -> StepQueue:
	var q := StepQueue.new()
	var left := [3]
	q.add(func() -> void: _seen.append("a"))
	q.add_background(func() -> void: _seen.append("b"))
	q.add_while(
		func() -> bool:
			left[0] -= 1
			_seen.append("c%d" % left[0])
			return left[0] > 0
	)
	q.add(func() -> void: _seen.append("d"))
	return q


const ORDER: Array[String] = ["a", "b", "c2", "c1", "c0", "d"]


func test_finish_does_all_in_order() -> void:
	var q := _queue()
	q.finish()
	assert_eq(_seen, ORDER)
	assert_true(q.is_empty())


func test_run_comes_to_the_same_in_steps() -> void:
	var q := _queue()
	assert_false(q.run(0.0))
	assert_eq(_seen, ["a"] as Array[String], "ein Schritt je Aufruf")
	var calls := 1
	while not q.run(0.0) and calls < 5000:
		calls += 1
		OS.delay_usec(200)
	assert_eq(_seen, ORDER)
	assert_true(calls >= 5, "auf mehrere Aufrufe verteilt: %d" % calls)


func test_finish_after_a_started_background_step() -> void:
	var q := _queue()
	q.run(0.0)
	q.run(0.0)
	q.finish()
	assert_eq(_seen, ORDER)


func test_drop_forgets_the_rest() -> void:
	var q := _queue()
	q.run(0.0)
	q.run(0.0)
	q.drop()
	assert_true(q.is_empty())
	assert_false(_seen.has("d"))
	q.add(func() -> void: _seen.append("e"))
	q.finish()
	assert_eq(_seen[-1], "e")


func test_next_goes_first() -> void:
	var order: Array[String] = []
	var steps := StepQueue.new()
	steps.add(func() -> void: steps.add_next(func() -> void: order.append("eins")))
	steps.add(func() -> void: order.append("zwei"))
	steps.finish()
	assert_eq(order, ["eins", "zwei"] as Array[String], "eingeschoben")
