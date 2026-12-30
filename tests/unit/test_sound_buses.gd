extends "res://tests/test_case.gd"
## Tests that single sounds follow the effects slider: every player sits on the SFX bus.


func test_horns_of_the_traffic() -> void:
	_check(CarSignals.new())


func test_building_and_demolishing() -> void:
	_check(BuildJuice.new())


func test_refusal_in_the_home_editor() -> void:
	_check(HomeEditorVisuals.new())


func _check(node: Node) -> void:
	node.call(&"_ready")  # the test runner has no running tree
	var seen := 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			seen += 1
			assert_eq(child.get(&"bus"), &"SFX", "Bus von %s" % node.get_script().get_global_name())
	assert_true(seen > 0, "Hat Klangquellen.")
	node.free()
