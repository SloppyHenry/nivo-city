extends "res://tools/dev/npc/nacht_gast.gd"
## One of the two games of `zwei.sh`: Anna buys and tunes a car before Ben joins, then takes
## another one, drives it and parks it. Ben says each time what he sees and takes a picture.

## PlayerModeSwitch.OWN_CAR; the class itself would load before the autoloads.
const OWN_CAR := -3
## The first one still in the way older games send it: one vinyl by number.
const FIRST := {
	"modell": "car_roadster",
	"lack": "#22c7e8",
	"vinyl": 3,
	"spoiler": "nc_heck_ducktail",
	"felge": "part_wheel_drift_gold",
	"unterboden": "#ff2fd0",
}
const SECOND := {
	"modell": "car_micro_city",
	"lack": "#ffe14a",
	"finish": 5,
	"felge": "nc_felge_spinner",
	"felge_art": 3,
	"kofferraum": "nc_koffer_anlage_3",
	"lagen":
	[
		{"motiv": "rauten", "farben": ["#2a1450", "#ff2fd0"]},
		{"motiv": "drache"},
		{"motiv": "zahl_42", "farben": ["#22e7ff"]}
	],
	"bumper_vorn": "part_bumper_f_widebody",
	"zoll": 4,
}

var _client: Node


func _go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	_name = args[3]
	if _name == "Ben":
		await _for("gekauft")
	await _join(int(args[1]))
	for _k: int in 240:
		await create_timer(1.0).timeout
		_client = root.find_child("GameClient", true, false)
		if _client != null and _client.get("state").get("welcomed") and _modes() != null:
			if _modes().get("avatar") != null:
				break
	if _modes() == null or _modes().get("avatar") == null:
		print("NACHT FEHLER %s: nicht im Spiel" % _name)
		quit(1)
		return
	print("NACHT %s: verbunden" % _name)
	_log_memory()
	_modes().get_parent().get_node("PixelViewport/SubViewport/Scene3D").add_child(_cam)
	await create_timer(8.0).timeout
	if _name == "Anna":
		await _anna()
	else:
		await _ben()
	if not OS.get_environment("SPEICHER").is_empty():
		await _keep_swapping()
	quit()


## With SPEICHER=1: Anna changes cars forty times, Ben watches; both log their memory.
func _keep_swapping() -> void:
	if _name != "Anna":
		await _for("gewechselt")
		return
	for _k: int in 20:
		await _tune(FIRST)
		await create_timer(1.0).timeout
		await _tune(SECOND)
		await create_timer(1.0).timeout
	await create_timer(30.0).timeout
	_mark("gewechselt", 1)


func _anna() -> void:
	var drive := root.find_child("DriveController", true, false)
	for _k: int in 60:
		if drive.get("own") != null:
			break
		await create_timer(0.5).timeout
	await _tune(FIRST)
	_mark("gekauft", FIRST)
	await _for("Ben_1")
	await _tune(SECOND)
	_mark("getauscht", SECOND)
	await _for("Ben_2")
	if not await _reach(drive.get("own")):
		print("NACHT FEHLER Anna: ihr eigenes Auto ist von keiner Seite das nächste")
		quit(1)
		return
	_modes().call("_enter", 2)
	await create_timer(1.0).timeout
	print("NACHT Anna sitzt im eigenen Auto: ", drive.get("driving_own"))
	_client.call(
		"request",
		func(id: int, me: String) -> Dictionary:
			var message: GDScript = load("res://src/game/net/music_message.gd")
			return message.call("change", id, me, {"aktion": "laut", "an": true})
	)
	Input.action_press(&"car_forward")
	await create_timer(1.5).timeout
	Input.action_release(&"car_forward")
	_mark("faehrt", 1)
	await _for("Ben_3")
	_modes().call("leave_car")
	await create_timer(1.0).timeout
	_mark("steht", 1)
	await _for("Ben_4")


## Memory every half minute into the log of this client (see speicher_lauf.gd).
func _log_memory() -> void:
	var probe: GDScript = load("res://tools/tuning/speicher_lauf.gd")
	while true:
		probe.call("line", _name)
		await create_timer(30.0).timeout


## On foot to where [param own] is the nearest car: a car of the traffic may stop right beside
## the figure and would be entered instead. Both doors, then close to the bumpers.
func _reach(own: Node3D) -> bool:
	var half: float = own.call("half_size").y + 0.6
	for _round: int in 3:
		for side: Vector2 in [
			Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, half), Vector2(0, -half)
		]:
			await _walk_to(own, side)
			if _modes().call("near_car") == OWN_CAR:
				return true
	return false


## On foot to [param side] (m) of [param own]: the server refuses jumps. Small steps where the
## way is blocked.
func _walk_to(own: Node3D, side: Vector2) -> void:
	var goal := own.position + own.basis.x.normalized() * side.x + own.basis.z.normalized() * side.y
	var stuck := 0
	for _k: int in 400:
		var me: Node3D = _modes().get("avatar")
		var way := Vector2(goal.x - me.position.x, goal.z - me.position.z)
		if way.length() < 0.4:
			break
		var before := me.position
		me.get("camera").set("yaw", atan2(way.x, way.y))
		Input.action_press(&"move_forward")
		await create_timer(0.25).timeout
		stuck = stuck + 1 if before.distance_to(me.position) < 0.2 else 0
		if stuck > 3:
			var step := way.limit_length(0.8)
			_modes().call("put", Vector2(me.position.x + step.x, me.position.z + step.y), 0.0, 1)
	Input.action_release(&"move_forward")
	var to: Vector3 = own.position - _modes().get("avatar").position
	print("NACHT Anna steht %.1f m neben ihrem Auto" % to.length())
	load("res://src/world/interiors/interior_home.gd").call(
		"_face", _modes().get("avatar"), atan2(to.x, to.z)
	)
	await create_timer(0.5).timeout


func _ben() -> void:
	await _say("1", _parked(), FIRST)
	await _for("getauscht")
	await create_timer(3.0).timeout
	await _say("2", _parked(), SECOND)
	await _for("faehrt")
	await create_timer(3.0).timeout
	await _say("3", _driven(), SECOND)
	await _hear(true)
	if _parked() != null:
		print("NACHT FEHLER Ben 3: das gefahrene Auto steht auch noch geparkt da")
	await _for("steht")
	await create_timer(3.0).timeout
	await _say("4", _parked(), SECOND)
	await _hear(false)
	await create_timer(6.0).timeout


## Whether Ben hears Anna's stereo as [param loud] says: one voice at her car, or none.
func _hear(loud: bool) -> void:
	var stereo := root.find_child("CarStereo", true, false)
	var voices: Array = []
	for _k: int in 30:
		await create_timer(0.5).timeout
		voices = stereo.get("_slots").filter(
			func(v: Node) -> bool: return not str(v.get("player_id")).is_empty()
		)
		if voices.size() == int(loud):
			break
	print("NACHT %s hört %d Anlagen" % [_right(voices.size() == int(loud)), voices.size()])
	for v: Node in voices:
		print("NACHT Ben: spielt %s, %.1f dB" % [v.get("playing"), v.get("volume_db")])
	if voices.size() != int(loud):
		print("NACHT Ben weiß: %s" % [stereo.get("_playing")])


func _right(ok: bool) -> String:
	return "ok Ben" if ok else "FEHLER Ben"


## Buys [param plan] like the workshop does and waits until the server agreed.
func _tune(plan: Dictionary) -> void:
	var message: GDScript = load("res://src/game/net/tuning_message.gd")
	_client.call(
		"request",
		func(id: int, me: String) -> Dictionary: return message.call("tune", id, me, plan)
	)
	for _k: int in 40:
		await create_timer(0.25).timeout
		if (_client.get("state").get("car_plan") as Dictionary).get("modell") == plan["modell"]:
			break
	print("NACHT Anna hat %s" % _client.get("state").get("car_plan").get("modell"))


## Compares the car [param car] Ben sees with [param plan] and takes its picture.
func _say(step: String, car: Node3D, plan: Dictionary) -> void:
	if car == null:
		print("NACHT FEHLER Ben %s: kein Auto von Anna" % step)
		_mark("Ben_" + step, 0)
		return
	var model: Object = _model_of(car)
	var typ := str(model.get("model").get("typ"))
	var missing: PackedStringArray = []
	for slot: String in ["spoiler", "bumper_vorn"]:
		if plan.has(slot) and car.find_child("Tuning_" + str(plan[slot]), true, false) == null:
			missing.append(slot)
	if plan.has("felge") and car.find_child("Felge", true, false) == null:
		missing.append("felge")
	if int(plan.get("felge_art", 0)) == 3:
		var rim := car.find_child("Felge", true, false).get_child(0) as MeshInstance3D
		if rim.get_surface_override_material(0) is not ShaderMaterial:
			missing.append("Chromfelge")
	var film: ShaderMaterial = model.get("look").get("_paint")[0].next_pass
	var layers: int = (plan.get("lagen", [1]) as Array).size()
	var kinds: PackedInt32Array = (
		film.get_shader_parameter(&"lage_art") if film != null else PackedInt32Array()
	)
	if kinds.size() - kinds.count(0) != layers:
		missing.append("Vinyls %s" % [kinds])
	var ok: bool = typ == plan["modell"] and missing.is_empty()
	print("NACHT %s Ben %s: %s, fehlt %s" % ["ok" if ok else "FEHLER", step, typ, missing])
	var at := car.global_position
	_cam.look_at_from_position(at + Vector3(3.6, 2.6, 5.2), at + Vector3.UP * 0.6)
	_cam.make_current()
	await create_timer(1.5).timeout
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("%sBen_%s.png" % [DIR, step])
	_mark("Ben_" + step, 1)


func _parked() -> Node3D:
	var cars := root.find_child("RemoteParkedCars", true, false)
	for car: Node3D in cars.get_children():
		if (car.get_meta(&"look") as Dictionary).is_empty() and not car.is_queued_for_deletion():
			return car
	return null


func _driven() -> Node3D:
	for p: Node in root.find_child("RemotePlayers", true, false).get_children():
		var car: Node3D = p.get("car")
		if car != null and car.visible:
			return car
	return null


func _model_of(car: Node3D) -> Object:
	return car.get_meta(&"model") if car.has_meta(&"model") else car.get_parent().get("car_model")


func _modes() -> Node:
	return root.find_child("PlayerModeSwitch", true, false)


func _for(label: String) -> void:
	for _k: int in 2400:
		if FileAccess.file_exists(DIR + label):
			return
		await create_timer(0.1).timeout
	print("NACHT FEHLER %s: wartet umsonst auf %s" % [_name, label])


func _mark(label: String, what: Variant) -> void:
	var file := FileAccess.open(DIR + label, FileAccess.WRITE)
	file.store_string(JSON.stringify(what))
	file.close()
