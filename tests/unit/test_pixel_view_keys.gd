extends "res://tests/test_case.gd"
## The view keys reach the world inside the pixel viewport; other keys stay outside.

const VIEW := "res://src/world/environment/pixel_viewport.gd"


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func test_only_the_view_keys_are_passed_on() -> void:
	var view: GDScript = load(VIEW)
	assert_true(view.call(&"_is_view_key", _key(KEY_V)), "V")
	assert_true(view.call(&"_is_view_key", _key(KEY_G)), "G")
	assert_false(view.call(&"_is_view_key", _key(KEY_F)), "F")


func test_one_press_passes_once_and_shortcuts_stay_outside() -> void:
	var view: GDScript = load(VIEW)
	var press := _key(KEY_V)
	var passed := 0
	var held := _key(KEY_V)
	held.echo = true
	var release := _key(KEY_V)
	release.pressed = false
	for event: InputEventKey in [press, held, held, release]:
		passed += 1 if view.call(&"_is_view_key", event) else 0
	assert_eq(passed, 1, "one press")
	var ctrl := _key(KEY_V)
	ctrl.ctrl_pressed = true
	assert_false(view.call(&"_is_view_key", ctrl), "Ctrl+V is pasting")


## The windows that use V or G register themselves, so the keys are not passed on.
func test_inventory_and_chat_count_as_windows() -> void:
	var inventory := InventoryPanel.new()
	assert_true(inventory.is_in_group(MouseCapture.OVERLAY_GROUP), "inventory")
	inventory.free()
	var chat := FileAccess.get_file_as_string("res://src/ui/hud/chat_panel.gd")
	assert_true(chat.contains("add_to_group(MouseCapture.OVERLAY_GROUP)"), "chat field")
	var card := FileAccess.get_file_as_string("res://src/game/instruments/instrument_card.gd")
	assert_true(card.contains("add_to_group(MouseCapture.OVERLAY_GROUP)"), "instrument")


## The home editor takes V and G itself, before they could reach the world.
func test_home_editor_keeps_its_keys() -> void:
	var code := FileAccess.get_file_as_string("res://src/world/interiors/home_editor_input.gd")
	assert_true(code.contains("KEY_V:") and code.contains("KEY_G:"), "editor shortcuts")
