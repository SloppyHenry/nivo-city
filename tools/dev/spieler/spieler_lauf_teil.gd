extends Node
## Sequence for [code]spieler_lauf.gd[/code]: real figure, real keys.

const InnenStart := preload("res://tools/dev/innenraum/innen_start.gd")
const SHOTS := "res://.tmp/shots/spieler/"

var _fails := 0
var _modes: PlayerModeSwitch
var _client: GameClient
var _drive: DriveController
var _interiors: InteriorGame


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("SPIELER ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(3.0)
	await _car_round()
	await _shop_after_car()
	await _jump()
	await _cold()
	await _home()
	print("SPIELER ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## In and out of the own car twice: afterwards the figure can get in again.
func _car_round() -> void:
	var car := Vector2(_drive.own.position.x, _drive.own.position.z)
	var side := Vector2(cos(_drive.own.physics.yaw), -sin(_drive.own.physics.yaw)) * 2.4
	_modes.put(car - side, 0.0, PlayerModeSwitch.Mode.FUSS)
	await _wait(1.0)
	_aim_at(car)
	_check(_modes.can_enter(), "am eigenen Auto: Einsteigen möglich")
	for round: int in 2:
		await _key(KEY_E)
		await _wait(1.2)
		_check(_modes.mode == PlayerModeSwitch.Mode.AUTO, "Runde %d: eingestiegen" % round)
		Input.action_press("car_forward")
		await _wait(1.0)
		Input.action_release("car_forward")
		await _wait(1.5)
		await _key(KEY_E)
		await _wait(1.5)
		_check(_modes.mode == PlayerModeSwitch.Mode.FUSS, "Runde %d: ausgestiegen" % round)
		_report("nach Ausstieg %d" % round)
		_check(_modes.can_enter(), "Runde %d: neben dem Auto wieder Einsteigen" % round)
		_check(_prompt("ActionPrompt"), "Runde %d: Hinweis [E] Einsteigen sichtbar" % round)
	await _shot("1_nach_ausstieg")


## After the car: a vending machine still answers F.
func _shop_after_car() -> void:
	var spot := get_tree().current_scene.find_child("*", true, false)
	for n: Node in get_tree().current_scene.find_children("*", "ShopSpot", true, false):
		spot = n
	var shop := spot as ShopSpot
	if shop == null or shop.map == null:
		print("  (kein Laden in der Karte)")
		return
	var me := _modes.spot()
	var is_machine := func(s: Dictionary) -> bool: return str(s["art"]) == ShopRules.VENDING
	var machines := shop.map.sites.filter(is_machine)
	if machines.is_empty():
		print("  (kein Automat in der Karte)")
		return
	var best: Dictionary = machines[0]
	for s: Dictionary in machines:
		if (
			Vector2(float(s["x"]), float(s["z"])).distance_to(me)
			< Vector2(float(best["x"]), float(best["z"])).distance_to(me)
		):
			best = s
	_modes.put(Vector2(float(best["x"]), float(best["z"])), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _wait(1.0)
	_report("am Laden")
	_check(not shop.nearest().is_empty(), "nach dem Auto: Laden erkannt")
	_check(_prompt("KartenHinweis"), "Laden-Hinweis als Tastenkappe sichtbar")
	await _shot("2_laden_hinweis")
	await _key(KEY_F)
	await _wait(0.8)
	var card := (get_tree().current_scene.get_node("Bestellkarte") as ShopOrder).card
	_check(card.visible, "Karte des Automaten sichtbar")


## Space: the body rises about half a metre and lands.
func _jump() -> void:
	var av := _modes.avatar
	var peak := 0.0
	Input.action_press("jump")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("jump")
	var shot := false
	for i: int in 90:
		await get_tree().physics_frame
		peak = maxf(peak, av.body.position.y)
		if not shot and i == 14:
			shot = true
			await _shot("3_sprung")
	print("  Sprunghöhe %.2f m" % peak)
	_check(peak > 0.35 and peak < 0.8, "Leertaste springt (%.2f m)" % peak)
	_check(absf(av.body.position.y) < 0.01, "gelandet")


## Snow: the figure standing still shivers, never cheers.
func _cold() -> void:
	WeatherView.forced = "schnee"
	var motion := _modes.avatar.body.motion
	var seen := {}
	for i: int in 26:
		await _wait(0.5)
		var g := motion.current_gesture()
		if not g.is_empty():
			seen[g] = true
		if g == "bibbern" and not seen.has("_shot"):
			seen["_shot"] = true
			await _shot("4_bibbern")
		var anim := _modes.avatar.body.player.current_animation
		if anim == "jubeln" or anim == "Victory":
			seen["_jubel"] = true
	print("  Gesten im Schnee: %s, Schnee %.2f" % [seen.keys(), WeatherView.snow_now])
	_check(not seen.has("_jubel"), "kein Jubeln im Stand")
	WeatherView.forced = ""
	_check(seen.has("bibbern"), "bibbert im Schnee")


func _home() -> void:
	_interiors.enter_saved(ServerPlace.home_of(_client.state.player_id))
	var use := _interiors.get_node_or_null("MoebelNutzen") as HomeUse
	var ok := await _until(
		func() -> bool:
			return (
				_interiors.home.is_inside()
				and not _interiors.home.busy
				and not _interiors.home.furnishing.piece_nodes.is_empty()
			),
		20.0
	)
	_check(ok and use != null, "in der eigenen Wohnung")
	if not ok or use == null:
		return
	await _wait(1.5)
	for teil: String in ["stuhl", "sofa"]:
		await _sit(use, teil)
	await _stove(use)


func _sit(use: HomeUse, prefix: String) -> void:
	var node := _piece(prefix)
	if node == null:
		print("  (kein %s in der Wohnung)" % prefix)
		return
	var uid := str(node.get_meta("uid", ""))
	await _stand_before(node)
	_check(str(use.target.get("uid", "")) == uid, "%s ist das Ziel" % prefix)
	_check(_prompt("MoebelHinweis"), "%s: Hinweis als Tastenkappe" % prefix)
	await _shot("5_hinweis_%s" % prefix)
	await _key(KEY_F)
	var sat := await _until(func() -> bool: return use.get("_seat_uid") == uid, 5.0)
	_check(sat, "%s: sitzt" % prefix)
	await _wait(2.5)
	# The room state rebuilds the furnishing: fetch the piece again.
	node = _interiors.home.furnishing.piece_nodes.get(uid) as Node3D
	if node == null:
		_check(false, "%s nach dem Hinsetzen wiedergefunden" % prefix)
		return
	var av := _modes.avatar
	var hips := av.body.bone_position("Hips")
	var seat_y := node.global_position.y + HomeUseLook.seat_height(HomeUseLook.teil_of(node))
	var local := node.global_transform.affine_inverse() * hips
	var size := HomeUseAim.footprint(HomeUseLook.teil_of(node))
	print("  %s: Hüfte %.2f über Sitz, lokal %s, Maße %s" % [prefix, hips.y - seat_y, local, size])
	_check(absf(hips.y - seat_y - 0.08) < 0.15, "%s: Hüfte auf der Sitzfläche" % prefix)
	var knee := node.global_transform.affine_inverse() * av.body.bone_position("LowerLeg.L")
	print("  %s: Knie lokal %s" % [prefix, knee])
	_check(absf(local.z) < size.y * 0.5, "%s: Hüfte über dem Möbel" % prefix)
	_check(knee.z < -size.y * 0.5, "%s: Knie vor der Vorderkante" % prefix)
	_check(_prompt("MoebelHinweis"), "%s: Aufstehen-Hinweis" % prefix)
	av.camera.yaw = HomeUseLook.seat_yaw(node) + PI * 0.6
	await _wait(0.8)
	await _shot("6_sitzt_%s" % prefix)
	await _key(KEY_F)
	var up := await _until(func() -> bool: return use.get("_seat_uid") == "", 5.0)
	_check(up, "%s: aufgestanden" % prefix)
	await _wait(0.5)


func _stove(use: HomeUse) -> void:
	var node := _piece("herd")
	if node == null:
		print("  (kein Herd)")
		return
	await _stand_before(node)
	print("  Herd-Ziel: %s" % use.target.get("teil", ""))
	_check(str(use.target.get("teil", "")).begins_with("herd"), "Herd ist das Ziel")
	var before := str(use.get("_verb"))
	await _key(KEY_F)
	await _wait(1.5)
	print("  Herd: %s -> %s" % [before, use.get("_verb")])
	_check(before != str(use.get("_verb")), "F schaltet den Herd")
	await _shot("7_herd")


func _stand_before(node: Node3D) -> void:
	var av := _modes.avatar
	var at := HomeUseLook.stand_point(node)
	av.global_position = Vector3(at.x, av.global_position.y, at.z)
	var d := node.global_position - av.global_position
	av.yaw = atan2(d.x, d.z)
	av.rotation.y = av.yaw
	av.camera.yaw = av.yaw
	await _wait(0.8)


func _piece(prefix: String) -> Node3D:
	var pieces: Dictionary = _interiors.home.furnishing.piece_nodes
	for uid: String in pieces:
		var n := pieces[uid] as Node3D
		if n != null and HomeUseLook.teil_of(n).begins_with(prefix):
			return n
	return null


func _prompt(prompt_name: String) -> bool:
	for n: Node in get_tree().current_scene.find_children(prompt_name, "ActionPrompt", true, false):
		if (n as ActionPrompt).showing():
			return true
	return false


func _report(label: String) -> void:
	var av := _modes.avatar
	print(
		(
			"  [%s] mode %d avatar %s near %d blocked %s"
			% [label, _modes.mode, av != null, _modes.near_car(), MouseCapture.blocked(get_tree())]
		)
	)


func _boot() -> bool:
	var t_end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < t_end:
		i += 1
		InnenStart.free_run()
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_client = w.get_node_or_null("GameClient") as GameClient
		_drive = w.get_node_or_null("DriveController") as DriveController
		_interiors = w.get_node_or_null("InteriorGame") as InteriorGame
		if _modes != null and _modes.avatar == null and _client != null and _client.state.welcomed:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		if _modes != null and _modes.avatar != null and _drive.own != null and _interiors != null:
			return true
	return false


func _aim_at(target: Vector2) -> void:
	var d := target - _modes.spot()
	_modes.avatar.camera.yaw = atan2(d.x, d.y)
	_modes.avatar.yaw = atan2(d.x, d.y)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _until(cond: Callable, max_s: float) -> bool:
	var t_end := Time.get_ticks_msec() + int(max_s * 1000.0)
	while Time.get_ticks_msec() < t_end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	if not ok:
		_fails += 1


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(SHOTS + label + ".png")
	get_tree().root.get_texture().get_image().save_png(path)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
