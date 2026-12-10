extends SceneTree
## Inventory, NPC orders and the counter game in a real single player game, driven by keys:
## takes an order (J, 2), starts a shift at the fries stand, plays one counter round (K, 1–4,
## Enter) and shows the inventory (I).
##   godot --path . --resolution 1280x720 --script tools/dev/bilder/inventar_shot.gd
## Dynamically typed: game classes only exist after the first frame.
## Images: user://inventar_shot/*.png. End: "INVENTAR SHOT fertig".

const SHOTS := "user://inventar_shot/"

var _hud: Node = null
var _client: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	if not await _boot():
		print("INVENTAR SHOT FEHLER: Spiel nicht bereit")
		quit(1)
		return
	await _keys([KEY_J])
	await _shot("1_auftraege")
	await _keys([KEY_2])
	await _wait(0.5)
	_client.call(&"request_shift", "pommesbude")
	await _wait(0.5)
	await _keys([KEY_J, KEY_K])
	await _wait(0.5)
	await _play_round()
	await _keys([KEY_I])
	await _wait(0.5)
	await _shot("4_inventar")
	await _keys([KEY_TAB, KEY_TAB, KEY_TAB])
	await _wait(0.3)
	await _shot("5_inventar_geld_ruf")
	print("INVENTAR SHOT fertig: ", JSON.stringify(_client.state.life.get("inventar", [])))
	quit()


## Serves every order right; one picture halfway and one of the result.
func _play_round() -> void:
	var orders: Array = _client.state.life.get("minispiel", {}).get("bestellungen", [])
	for i: int in orders.size():
		var keys: Array[Key] = []
		for item: Variant in orders[i]:
			keys.append(KEY_1 + int(item) as Key)
		await _keys(keys)
		if i == 1:
			await _shot("2_theke")
		await _keys([KEY_ENTER])
	await _wait(0.8)
	await _shot("3_theke_ergebnis")


func _boot() -> bool:
	for i: int in 6000:
		await process_frame
		var w := current_scene
		if w == null or not w.has_node("GameClient"):
			continue
		_client = w.get_node("GameClient")
		_hud = w.get_node("Hud")
		if _client.state.welcomed:
			await _wait(2.0)
			return true
	return false


func _keys(codes: Array) -> void:
	for code: Variant in codes:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.pressed = true
		root.push_input(key)
		await process_frame
		key = key.duplicate()
		key.pressed = false
		root.push_input(key)
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(SHOTS + name + ".png")
	print("BILD ", ProjectSettings.globalize_path(SHOTS + name + ".png"))
