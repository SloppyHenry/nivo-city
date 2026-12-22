extends "res://tests/test_case.gd"
## Idle gestures from `resources/avatar/leerlauf_gesten.json`: the situation wins (cold:
## shiver, locked car: stamp), otherwise varied general gestures, never the cheer.


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func test_table_is_readable_and_has_no_cheer() -> void:
	var ids: Array[String] = []
	for g: Dictionary in IdleGestures.table():
		ids.append(str(g["id"]))
		assert_false(str(g.get("clip", "")) == "jubeln", "%s cheers" % g["id"])
		for step: Array in g.get("blick", []):
			assert_eq(step.size(), 7, "%s: look step with 7 numbers" % g["id"])
	for id: String in ["bibbern", "aufstampfen", "umschauen"]:
		assert_true(id in ids, id)


func test_cold_shivers_and_locked_car_stamps() -> void:
	var rng := _rng()
	for i: int in 10:
		assert_eq(str(IdleGestures.pick({"kalt": true}, 30.0, "", rng)["id"]), "bibbern")
	assert_eq(str(IdleGestures.pick({"abgeschlossen": true}, 2.0, "", rng)["id"]), "aufstampfen")
	var stamp := IdleGestures.by_id("aufstampfen")
	assert_false(str(stamp.get("clip", "")).is_empty(), "stamping has a body clip")


func test_general_gestures_vary_and_wait_their_time() -> void:
	var rng := _rng()
	assert_true(IdleGestures.pick({}, 1.0, "", rng).is_empty(), "nothing right away")
	var seen := {}
	var last := ""
	for i: int in 40:
		var g := IdleGestures.pick({}, 60.0, last, rng)
		assert_false(g.is_empty())
		assert_false(str(g["id"]) == last, "never twice in a row")
		last = str(g["id"])
		seen[last] = true
		assert_false(str(g.get("wenn", "")) != "", "no situational one without its situation")
	assert_true(seen.size() >= 3, "varied: %s" % [seen.keys()])
