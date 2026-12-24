extends Node
## Sequence for [code]spielweg.gd[/code].

const DIR := "res://.tmp/spielweg/"
const CASH := 40000
const WANTED := &"car_micro_city"

var _world: Node
var _modes: PlayerModeSwitch
var _game: InteriorGame
var _drive: DriveController
var _client: GameClient
var _spot: WorkshopSpot
var _failed: PackedStringArray = []


func start() -> void:
	if not await _boot():
		print("SPIELWEG ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _to_the_picture()
	if _spot._near():
		await _shop()
		await _to_the_car()
		_failed.append("Neuladen abgebrochen")
		await _reload()
	print("SPIELWEG ERGEBNIS ", "ok" if _failed.is_empty() else "FEHLER %s" % [_failed])


func _boot() -> bool:
	if not await _enter_world(null):
		return false
	if _modes.avatar == null:
		var life := _world.find_child("CityLife", true, false) as CityLife
		while life.vehicles == null or life.vehicles.vehicles.is_empty():
			await _wait(0.5)
		var car: Node3D = life.vehicles.vehicles[0]
		var at := car.position + car.basis.x.normalized() * 5.0
		_modes.put(Vector2(at.x, at.z), 0.0, 1)
	await _wait(5.0)
	var core: ServerCore = _world.find_children("*", "GameHost", true, false)[0].server_core()
	core.record(GameMessage.LOCAL_PLAYER).wallet.cash = CASH
	# Asking for the build one already has costs nothing and brings a fresh state.
	_client.request(func(id: int, me: String) -> Dictionary: return TuningMessage.tune(id, me, {}))
	await _until(func() -> bool: return _client.state.cash == CASH)
	await _until(func() -> bool: return _drive.own != null)
	_check("eigenes Auto geparkt", _drive.own != null)
	return true


## Waits for a world other than [param old] and takes its parts.
func _enter_world(old: Node) -> bool:
	var before := old.get_instance_id() if old != null else 0
	var t_end := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		_world = get_tree().current_scene
		if _world == null or _world.get_instance_id() == before:
			continue
		if not _world.has_node("Werkstatt") or WorldLoadScreen.is_active():
			continue
		var session := _world.get_node_or_null("GameSession") as GameSession
		if session == null or session.is_booting():
			continue
		_client = _world.get_node("GameClient")
		if not _client.state.welcomed:
			continue
		_modes = _world.get_node("PlayerModeSwitch")
		_game = _world.get_node("InteriorGame")
		_drive = _world.get_node("DriveController")
		_spot = _world.get_node("Werkstatt")
		return true
	return false


## Into the apartment if the game did not start there, then in front of the picture.
func _to_the_picture() -> void:
	var home := _game.home
	await _until(func() -> bool: return not home.busy)
	if not home.is_inside():
		print("SPIELWEG Start draußen, gehe hinein")
		home.go_home(_modes.avatar, {})
		await _until(func() -> bool: return home.is_inside() and not home.busy)
	await _until(func() -> bool: return _spot._picture != null)
	_check("Bild hängt in der Wohnung", _spot._picture != null)
	if _spot._picture == null:
		return
	await _wait(1.0)
	var at := _spot._picture.global_position
	var into := _spot._picture.global_basis.z
	print("SPIELWEG Wohnung ", home.model_key, ", Abstand ", at.distance_to(_modes.avatar.position))
	for side: float in [1.0, -1.0]:
		await _go(at + into * side * 0.9, 6.0)
		_look_at(at)
		await _wait(0.4)
		if _spot._near():
			break
	_check("zu Fuß vor dem Bild", _spot._near())
	await _shot("1_bild")


func _shop() -> void:
	await _press(&"interact")
	_check("Werkstatt offen", _spot._ui != null)
	if _spot._ui == null:
		return
	var ui := _spot._ui
	await _wait(1.0)
	await _shot("2_werkstatt")
	await _press(&"ui_right")
	_check("Micro zuerst im Angebot", ui.view_state()["typ"] == WANTED)
	await _press(&"ui_accept")
	await _shot("3_nachfrage")
	_check("noch nicht gekauft", _client.state.cash == CASH)
	await _press(&"ui_accept")
	await _until(func() -> bool: return TuningRules.car_type(_client.state.car_plan) == WANTED)
	print("SPIELWEG gekauft, Bargeld ", _client.state.cash)
	_check("Micro gekauft", _client.state.cash == CASH - 9000)
	_check("altes Auto in der Garage", _client.state.garage.has("car_jdm_coupe"))
	await _press(&"ui_accept")  # groups
	await _press(&"ui_accept")  # paint
	while ui._field() != "vinyl":
		await _press(&"ui_right")
	await _press(&"ui_down")
	await _press(&"ui_accept")
	await _press(&"ui_cancel")
	while ui._group != 2:
		await _press(&"ui_right")
	await _press(&"ui_accept")
	for field: String in ["spoiler", "bumper_vorn"]:
		while ui._field() != field:
			await _press(&"ui_right")
		await _press(&"ui_down")
		await _press(&"ui_accept")
		await _wait(0.5)
	await _shot("4_umgebaut")
	var plan := _client.state.car_plan
	print("SPIELWEG Bauplan ", plan)
	_check("Vinyl gekauft", int(plan.get("vinyl", 0)) == 1)
	_check("Spoiler gekauft", not str(plan.get("spoiler", "")).is_empty())
	_check("Bumper gekauft", not str(plan.get("bumper_vorn", "")).is_empty())
	for i: int in 4:
		if _spot._ui != null:
			await _press(&"ui_cancel")
	_check("Werkstatt zu", _spot._ui == null)


## Out onto the street next to the own car, in, off, and out again.
func _to_the_car() -> void:
	await _game.home.leave(_modes.avatar, _modes.avatar.global_position)
	await _wait(1.0)
	var own := _drive.own
	_check("draußen steht der Micro", own != null and own.model.typ == WANTED)
	if own == null:
		return
	_to_the_kerb(own)
	await _until(func() -> bool: return not _modes.indoors)
	await _wait(1.5)
	_look_at(own.position)
	await _wait(1.0)
	await _shot("5_am_auto")
	_parts(own, "geparkt")
	print("SPIELWEG nächstes Auto ", _modes.near_car(), ", eigenes ", PlayerModeSwitch.OWN_CAR)
	await _press(&"enter_car")
	await _wait(1.0)
	_check("sitzt im eigenen Auto", _drive.car != null and _drive.driving_own)
	if _drive.car == null:
		return
	_parts(_drive.car, "gefahren")
	var far := await _drive_off(&"car_forward")
	await _shot("6_fahrt")
	if far <= 5.0:  # another car right ahead: the way back has to be free
		far = maxf(far, await _drive_off(&"car_back"))
	_check("Auto fährt", far > 5.0)
	Input.action_press(&"car_brake")
	await _wait(3.0)
	Input.action_release(&"car_brake")
	await _press(&"enter_car")
	await _wait(2.0)
	_check("wieder ausgestiegen", _modes.mode == PlayerModeSwitch.Mode.FUSS)
	_check("Auto steht als Micro da", _drive.own != null and _drive.own.model.typ == WANTED)
	if _drive.own != null:
		_parts(_drive.own, "wieder geparkt")
		_look_at(_drive.own.position)
	await _wait(0.5)
	await _shot("7_ausgestiegen")


## Saves, loads the save into a new world and drives on with the same car.
func _reload() -> void:
	var plan := _client.state.car_plan.duplicate(true)
	var garage := _client.state.garage.duplicate(true)
	var cash := _client.state.cash
	var stood := _drive.own.position
	var game: GameSession = _world.get_node("GameSession")
	_check("gespeichert", game.quick_save())
	_check("Laden begonnen", game.quick_load())
	if not await _enter_world(_world):
		_check("Welt nach dem Laden", false)
		return
	await _until(func() -> bool: return _drive.own != null and _drive.own.shown_plan == plan)
	await _wait(3.0)
	_check("Bauplan nach dem Laden", _client.state.car_plan == plan)
	_check("Garage nach dem Laden", _client.state.garage == garage)
	_check("Bargeld nach dem Laden", _client.state.cash == cash)
	var own := _drive.own
	_check("Micro nach dem Laden", own != null and own.model.typ == WANTED)
	if own == null:
		return
	print("SPIELWEG nach dem Laden %.1f m daneben" % own.position.distance_to(stood))
	_check("Auto am alten Platz", own.position.distance_to(stood) < 1.0)
	_parts(own, "nach dem Laden")
	_to_the_kerb(own)
	await _wait(1.5)
	_look_at(own.position)
	await _wait(0.5)
	await _shot("8_geladen")
	await _press(&"enter_car")
	await _wait(1.0)
	_check("sitzt nach dem Laden im eigenen Auto", _drive.car != null and _drive.driving_own)
	if _drive.car != null:
		_parts(_drive.car, "gefahren nach dem Laden")
	_failed.erase("Neuladen abgebrochen")


## Holds [param pedal] for four seconds; metres covered, and how close a parked car stood.
func _drive_off(pedal: StringName) -> float:
	var from := _drive.car.position
	var parked: float = _modes.locked_near.call(Vector2(from.x, from.z))
	Input.action_press(pedal)
	await _wait(4.0)
	Input.action_release(pedal)
	var far := from.distance_to(_drive.car.position)
	print("SPIELWEG %s %.1f m, geparktes Auto bei %.1f m" % [pedal, far, parked])
	return far


## Beside [param own] on the kerb side: on the lane the traffic would stop between them.
func _to_the_kerb(own: PlayerCar) -> void:
	var beside := own.position - own.basis.x.normalized() * 1.9
	_modes.put(Vector2(beside.x, beside.z), 0.0, 1)


func _parts(car: PlayerCar, when: String) -> void:
	var on := car.find_children("Tuning_*", "Node3D", true, false).map(
		func(n: Node) -> String: return str(n.name)
	)
	print("SPIELWEG %s: %s mit %s" % [when, car.model.typ, on])
	_check("Teile am Auto (%s)" % when, on.size() >= 2)


func _check(what: String, ok: bool) -> void:
	print("SPIELWEG %s: %s" % ["ok" if ok else "FEHLER", what])
	if not ok:
		_failed.append(what)


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		for i: int in 3:
			await get_tree().process_frame
	await _wait(0.3)


func _look_at(goal: Vector3) -> void:
	var d := goal - _modes.avatar.position
	InteriorHome._face(_modes.avatar, atan2(d.x, d.z))


func _go(goal: Vector3, sec: float) -> void:
	var t_end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < t_end:
		var d := goal - _modes.avatar.position
		if Vector2(d.x, d.z).length() < 0.3:
			break
		_modes.avatar.camera.yaw = atan2(d.x, d.z)
		Input.action_press(&"move_forward")
		await get_tree().physics_frame
	Input.action_release(&"move_forward")


func _until(cond: Callable) -> void:
	var t_end := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < t_end and not cond.call():
		await get_tree().process_frame


func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i: int in 3:
		await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(DIR + label + ".png")


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
