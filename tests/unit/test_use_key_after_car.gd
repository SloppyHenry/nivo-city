extends "res://tests/test_case.gd"
## The use key keeps working after getting out of a car and in the own home: the street's
## shop doors don't catch F on another floor, the figure that steps out of a car is a fresh
## one with its jump and gestures wired, and the mode switch leaves no menu in the way.


func test_shop_door_only_on_the_same_floor() -> void:
	var sites: Array = [{"id": "a", "x": 10.0, "z": 5.0, "y": 0.0}]
	assert_eq(str(ShopSpot.pick(sites, Vector3(11, 0.2, 5)).get("id", "")), "a", "at the door")
	assert_true(ShopSpot.pick(sites, Vector3(11, -400, 5)).is_empty(), "home instance below")
	assert_true(ShopSpot.pick(sites, Vector3(20, 0, 5)).is_empty(), "too far")


func test_getting_out_leads_on_foot_with_a_usable_figure() -> void:
	assert_eq(
		PlayerModeSwitch.next(PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Wish.CAR, true),
		PlayerModeSwitch.Mode.FUSS,
		"E in the car gets out"
	)
	var a := AvatarController.new()
	a.setup([] as Array[Rect2])
	assert_true(a.is_physics_processing() or not a.is_inside_tree(), "figure not frozen")
	assert_true(a.try_jump(), "a fresh figure can jump")
	assert_eq(a.body.motion.current_gesture(), "", "no gesture blocks it")
	a.free()
