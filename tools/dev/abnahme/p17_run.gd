extends SceneTree
## Shared steps of the package 17 window test ([code]p17_karte_einstellungen.gd[/code]): frames,
## checks, mouse clicks, keys and real gamepad events (like b6_pad_test), menu entries, pictures.

var bm: Node = null
var ok := 0
var total := 0
var deck := false


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	ok += 1 if cond else 0
	print("P17 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func shot(name: String) -> void:
	await frames(20)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	var tag := "deck_" if deck else ""
	var path := "res://.tmp/shots/p17_%s%s.png" % [tag, name]
	root.get_texture().get_image().save_png(path)
	print("P17 Bild %s" % ProjectSettings.globalize_path(path))


func joy(index: int, wait: int = 14) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(wait)


func key(code: Key, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.shift_pressed = shift
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)


func click(p: Vector2) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p * k
		e.global_position = e.position
		Input.parse_input_event(e)
		await frames(3)


## Clicks the visible control [param node].
func press(node: Control) -> void:
	await click(node.get_global_rect().get_center())
	await frames(4)


## Index of the "Karte" menu entry whose callback key is [param key].
func entry_index(key_name: String) -> int:
	for i: int in BuildDockFrame.MAP_MENU.size():
		if BuildDockFrame.MAP_MENU[i][2] == key_name:
			return i
	return -1


## Opens "Karte ▾" with the mouse and picks entry [param key_name] with arrows and Enter.
func menu_mouse(key_name: String) -> bool:
	var menu := root.find_child("KarteMenue", true, false) as MenuButton
	if menu == null:
		return false
	await press(menu)
	if not menu.get_popup().visible:
		return false
	for i: int in entry_index(key_name) + 1:
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(6)
	return true


## Opens "Karte ▾" with Start and picks entry [param key_name] with the D-pad and A.
func menu_pad(key_name: String) -> bool:
	await joy(JOY_BUTTON_START)
	var menu := root.find_child("KarteMenue", true, false) as MenuButton
	if menu == null or not menu.get_popup().visible:
		return false
	# Start focuses the first entry already ([method BuildDock.open_map_menu]).
	for i: int in entry_index(key_name):
		await joy(JOY_BUTTON_DPAD_DOWN, 6)
	await joy(JOY_BUTTON_A)
	await frames(6)
	return true


## Focuses [param node] with D-pad steps (down/up to its row, then right) and presses A.
func pad_press(_dialog: Control, node: Control) -> bool:
	for i: int in 40:
		var at := root.gui_get_focus_owner() as Control
		if at == node:
			await joy(JOY_BUTTON_A)
			return true
		var dy := (
			0.0
			if at == null
			else node.get_global_rect().get_center().y - at.get_global_rect().get_center().y
		)
		var button := JOY_BUTTON_DPAD_RIGHT
		if dy > 4.0:
			button = JOY_BUTTON_DPAD_DOWN
		elif dy < -4.0:
			button = JOY_BUTTON_DPAD_UP
		await joy(button, 4)
		await create_timer(0.4).timeout  # BuildPad repeats focus moves at most every 0.35 s
	return false


## Moves the editor camera to [param p] at [param h] m and waits.
func look(p: Vector2, h: float) -> void:
	bm.get("cam").call("jump_to", p, h)
	await frames(40)
