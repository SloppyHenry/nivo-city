extends Node
## Sequence for [code]haustier_spiel.gd[/code].

const SHOTS := "user://haustier_spiel/%s.png"
## Open pavement near the start for the walks.
const OPEN := Vector2(-3.0, 2.0)

var _world: Node
var _modes: PlayerModeSwitch
var _game: InteriorGame
var _client: GameClient
var _host: GameHost


func start() -> void:
	if not await _boot():
		print("HAUSTIER SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_host.get(&"_core").record(GameMessage.LOCAL_PLAYER).wallet.cash = 9000
	await _adopt("katze", "Mia", 0)
	await _adopt("igel", "Stachel", 1)
	await _adopt("hund", "Bello", 2)
	print("Tiere: ", _names())
	await _street_walk("t3", "hund")
	await _home()
	await _act("abgeben", "t2")
	await _adopt("esel", "Grauchen", 0)
	await _street_walk("t4", "esel")
	await _act("abgeben", "t1")
	await _adopt("maus", "Pieps", 1)
	await _street_walk("t5", "maus")
	var saved: Dictionary = _host.snapshot()
	print("Gespeichert: ", (saved.get("tiere", {}) as Dictionary).get("liste", []).size(), " Tiere")
	var loaded := SaveGame.sanitize(JSON.parse_string(JSON.stringify(_with_header(saved))))
	print("Geladen: ", PetRules.view(loaded.get("tiere", {}))["liste"].map(_name))
	print("HAUSTIER SPIEL ERGEBNIS fertig")


func _home() -> void:
	var av := _modes.avatar
	_game.home.go_home(av, {}, _game.call(&"_nearest_id", av.global_position))
	await _until(func() -> bool: return _game.home.is_inside() and not _game.home.busy)
	await _wait(2.0)
	var room := _game.home.room()
	var corner := _world.get_node("Tierecke") as PetHome
	var basket: Node3D = corner.get(&"_basket")
	var b := basket.global_position
	var out := room.global_basis * room.door_outward()
	av.position = b + out * 2.2 + Vector3.UP * 0.1
	_face(atan2(-out.x, -out.z))
	await _wait(1.5)
	await _shot("1_wohnung_koerbchen")
	await _close_up("1b_koerbchen_nah", b, out * 2.0 + Vector3.UP * 1.4)
	var panel := _world.get_node("Hud/Tierpanel") as PetPanel
	av.position = b + out * 0.9
	await _wait(0.5)
	print("Hinweis am Körbchen: ", corner.call(&"_target"))
	_press_e()
	await _wait(0.5)
	print("Panel offen: ", panel.visible)
	await _shot("2_tierpanel")
	await _act("streicheln", "t1")
	await _act("fuettern", "t1", {"gegenstand": "tierfutter"})
	panel.open("t1")
	await _wait(0.6)
	await _shot("3_tierpanel_mia")
	panel.close()
	print("Mia nach Füttern: ", _pet("t1"))
	var door := room.to_global(room.door_point()) - out * 0.8
	av.position = door
	await _wait(0.5)
	_game.home.leave(av, door)
	await _until(func() -> bool: return not _game.home.is_inside() and not _game.home.busy)
	await _wait(1.0)


func _street_walk(id: String, label: String) -> void:
	await _act("mitnehmen", id)
	await _wait(0.5)
	var companion := _world.get_node("Haustier") as PetCompanion
	print(label, " dabei: ", companion.along, " Körper: ", companion.follower != null)
	var av := _modes.avatar
	_modes.put(Vector2(OPEN.x, OPEN.y), PI, PlayerModeSwitch.Mode.FUSS)
	av = _modes.avatar
	await _wait(1.0)
	var start := av.position
	var yaw := av.yaw
	for i: int in 120:
		Input.action_press("move_forward")
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await _wait(0.4)
	_turn_camera(PI * 0.6)
	await _wait(0.8)
	if companion.follower != null:
		var pet := companion.follower.body
		print(
			label,
			": Abstand ",
			snappedf(pet.global_position.distance_to(av.position), 0.01),
			" m, gelaufen ",
			snappedf(av.position.distance_to(start), 0.1),
			" m, sichtbar ",
			pet.visible
		)
	await _shot("4_strasse_" + label)
	if companion.follower != null:
		var body := companion.follower.body
		print(
			label,
			" Tier bei ",
			body.global_position.snapped(Vector3.ONE * 0.01),
			" Figur ",
			av.position.snapped(Vector3.ONE * 0.01),
			" Mesh ",
			body.body.mesh.get_aabb().size,
			" im Baum ",
			body.is_visible_in_tree()
		)
		await _close_up("5_nah_" + label, body.global_position, Vector3(0.9, 2.4, -1.6))
	_turn_camera(-PI * 0.6)
	av.yaw = yaw
	await _act("dalassen", id)


func _adopt(art: String, name: String, fur: int) -> void:
	await _act("adoptieren", "", {"art": art, "name": name, "fell": fur})


func _act(action: String, pet: String, wish: Dictionary = {}) -> void:
	var errors: Array[String] = []
	var note := func(_code: String, text: String) -> void: errors.append(text)
	_client.rejected.connect(note)
	_client.request(
		func(rid: int, player: String) -> Dictionary:
			return PetMessage.act(rid, player, action, pet, wish)
	)
	await _wait(0.4)
	_client.rejected.disconnect(note)
	print("  ", action, " ", pet, " ", wish, " -> ", "ok" if errors.is_empty() else errors)


func _pet(id: String) -> Dictionary:
	for p: Variant in PetRules.view(_client.state.pets)["liste"]:
		if str(p["id"]) == id:
			return {
				"hunger": roundi(p["hunger"]),
				"zuneigung": roundi(p["zuneigung"]),
				"laune": p["laune"]
			}
	return {}


func _names() -> Array:
	return PetRules.view(_client.state.pets)["liste"].map(_name)


func _name(p: Variant) -> String:
	return "%s (%s, %s)" % [p["name"], p["art_name"], p["ort"]]


func _with_header(saved: Dictionary) -> Dictionary:
	var out := saved.duplicate(true)
	out["version"] = SaveGame.VERSION
	out["karte"] = {"art": SaveGame.KIND_NEONTAL, "id": "x", "name": "x", "pruefsumme": "x"}
	out["spieler"] = {"x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1}
	return out


func _press_e() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E
	e.pressed = true
	Input.parse_input_event(e)


func _turn_camera(amount: float) -> void:
	_modes.avatar.camera.yaw += amount


func _boot() -> bool:
	for i: int in 3000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame") or WorldLoadScreen.is_active() or i < 200:
			continue
		_world = w
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		_client = w.get_node("GameClient") as GameClient
		_host = w.get_node("GameHost") as GameHost
		if not _client.state.welcomed:
			continue
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
			await _wait(2.0)
		if _modes.avatar != null:
			return true
	return false


func _face(yaw: float) -> void:
	InteriorHome._face(_modes.avatar, yaw)


func _until(cond: Callable) -> bool:
	var t_end := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < t_end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


## A picture from a camera of its own at [param at] + [param off], looking at [param at].
func _close_up(label: String, at: Vector3, off: Vector3) -> void:
	var scene := _world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = at + off
	cam.look_at(at + Vector3.UP * 0.2, Vector3.UP)
	var before := cam.get_viewport().get_camera_3d()
	if before != null:
		cam.attributes = before.attributes
		cam.environment = before.environment
		cam.fov = before.fov
		cam.cull_mask = before.cull_mask
	cam.make_current()
	await _wait(0.3)
	await _shot(label)
	if before != null:
		before.make_current()
	cam.queue_free()


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS % label)
	print("Bild ", label)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
