extends "res://tests/test_case.gd"
## Street trees after a street change in the map editor ([StreetTreeFollow]) and lamps that stay
## ([LifeDecor]): only what differs is renewed.


func _tree(at: Vector3, model: String = "turmbaum_neon_laub", stored := false) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = "baeume"
	p.model = model
	p.on_profile = stored
	p.transform = Transform3D(Basis.IDENTITY, at)
	return p


func test_only_different_trees_come_and_go() -> void:
	var old: Array[GlbPlacement] = [
		_tree(Vector3(0.49, 7.0, 0.0)),
		_tree(Vector3(20, 0, 0)),
		_tree(Vector3(40, 2.0, 0), "a", true)
	]
	var now: Array[GlbPlacement] = [
		_tree(Vector3(0.51, 0.2, 0.0)),
		_tree(Vector3(20, 0, 3)),
		_tree(Vector3(40, 2.5, 0), "a", true)
	]
	assert_eq(StreetTreeFollow.without(old, now), old.slice(1), "the terrain lifts the first one")
	assert_eq(StreetTreeFollow.without(now, old), now.slice(1))
	assert_true(StreetTreeFollow.without(old, old).is_empty())


func _lamps(x: float) -> LampLayout:
	var out := LampLayout.new()
	out.add(Vector3(x, 0, 0), Vector3.BACK, LampLayout.Kind.BOX)
	return out


func test_lamps_are_compared_by_place() -> void:
	assert_true(LifeDecor.same(_lamps(1.0), _lamps(1.0)))
	assert_false(LifeDecor.same(_lamps(1.0), _lamps(1.5)))
	assert_false(LifeDecor.same(_lamps(1.0), LampLayout.new()))
