extends RefCounted
## Part of `b6_ready_test.gd`: opens "Karte prüfen" the way a player does it, the
## "Karte ▾" menu with the mouse, then arrow keys and Enter in the popup.


static func open_check(test: Object) -> bool:
	if not await test.call("_click_button", "Karte ▾"):
		return false
	await test.call("_frames", 5)
	var menu: Object = test.get("root").find_child("KarteMenue", true, false)
	if menu == null or not menu.get_popup().visible:
		return false
	for i: int in 5:
		await _press(test, KEY_DOWN)
	await _press(test, KEY_ENTER)
	return true


static func _press(test: Object, code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await test.call("_frames", 2)
