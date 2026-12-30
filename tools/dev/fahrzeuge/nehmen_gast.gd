extends "res://tools/dev/npc/nacht_gast.gd"
## One of the two games of `nehmen.sh`: gets into the car at the same moment as the other one.
## Whoever has it drives, gets out and leaves the game; the one refused has to be on foot, must
## not see the original any more and waits until it is back in the traffic.

const FUSS := 1
const AUTO := 2
## The original comes back at the latest after this long (s).
const BACK_S := 90
## Allowed difference (m) of street heights, and how long (s) the terrain may take to come in.
const SAME_M := 0.05
const TERRAIN_S := 90

var _car := ""
var _typ := ""


func _go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	_name = args[3]
	await _join(int(args[1]))
	for _k: int in 300:
		await create_timer(1.0).timeout
		if _modes() != null and _modes().get("avatar") != null and _active():
			break
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	_car = at["auto"]
	_typ = at["typ"]
	await create_timer(5.0).timeout
	_check("sieht das Auto im Verkehr", _seen())
	await _compare_heights()
	await _to_the_door(Vector2(at["x"], at["z"]))
	_mark("bereit_" + _name)
	await _for("bereit_Anna")
	await _for("bereit_Ben")
	var drive := root.find_child("DriveController", true, false)
	var me: Vector3 = _modes().get("avatar").position
	var own: Node3D = drive.get("own")
	var beside := INF if own == null else me.distance_to(own.position)
	_near(me)
	_look_at(_original().position)
	await _shot("1_vorher")
	await _same_moment()
	var alone := not OS.get_environment("OHNE_NUMMER").is_empty()
	if not alone or _name == "Anna":
		_modes().call("_enter", AUTO)
		_check("eingestiegen", drive.get("car") != null)
	var taken: Node3D = drive.get("car")
	if taken != null:
		var typ := str(taken.get("model").get("typ"))
		var good: bool = "Vehicle%d" % drive.get("number") == _car
		var far := taken.position.distance_to(me)
		_check("Auto steht noch da (%.1f m)" % far, far < 4.0)
		_check("ins richtige Auto (%s, eigenes %.1f m weg)" % [typ, beside], good)
	await create_timer(1.0).timeout
	await _shot("2_eingestiegen")
	await create_timer(1.0).timeout
	_mark("los")
	var mine: bool = _modes().get("mode") == AUTO
	print("NEHMEN %s: %s" % [_name, "hat das Auto" if mine else "abgewiesen, zu Fuß"])
	_mark("%s_%s" % ["faehrt" if mine else "fuss", _name])
	await create_timer(1.0).timeout
	var other := "Ben" if _name == "Anna" else "Anna"
	var both := FileAccess.file_exists(DIR + "faehrt_" + other) == mine
	_check("genau einer hat das Auto", not both)
	await create_timer(4.0).timeout
	_check("Original ist aus dem Verkehr", not _seen())
	if mine:
		await _drive_and_leave()
	else:
		await _stay(other)
	print("NEHMEN fertig " + _name)
	quit()


## Both go on in the same moment: Anna sets it once both have saved their picture.
func _same_moment() -> void:
	_mark("bild_" + _name)
	await _for("bild_Anna")
	await _for("bild_Ben")
	if _name == "Anna":
		var at := Time.get_unix_time_from_system() + 3.0
		FileAccess.open(DIR + "zeit_neu", FileAccess.WRITE).store_string(str(at))
		DirAccess.rename_absolute(DIR + "zeit_neu", DIR + "zeit")
	await _for("zeit")
	var goal := float(FileAccess.get_file_as_string(DIR + "zeit"))
	while Time.get_unix_time_from_system() < goal:
		await process_frame


## Streets and cars have the same height here as on the server.
func _compare_heights() -> void:
	var road: Object = _modes().get("_city").get("road")
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hoehen.json"))
	var worst := INF
	for _k: int in TERRAIN_S:
		worst = 0.0
		var top := 0.0
		for p: Array in points:
			var y: float = road.call("height_at", p[0], p[2], p[1])
			worst = maxf(worst, INF if is_nan(y) else absf(y - float(p[1])))
			top = maxf(top, float(p[1]))
		if worst <= SAME_M:
			print("NEHMEN %s: %d Punkte bis %.1f m Höhe" % [_name, points.size(), top])
			break
		await create_timer(1.0).timeout
	_check("Straßenhöhe wie auf dem Server (%.2f m)" % worst, worst <= SAME_M)
	var car := _original()
	var under: float = road.call("height_at", car.position.x, car.position.z, car.position.y)
	_check(
		"Auto steht auf der Straße (%.2f m)" % car.position.y, absf(car.position.y - under) < 0.2
	)
	var crowd: Node = root.find_child("TrafficMirror", true, false).get("life").get("citizens")
	var sunk := 0
	var seen := 0
	for c: Node3D in crowd.get("citizens"):
		if c.visible:
			var y: float = road.call("height_at", c.position.x, c.position.z, c.position.y)
			if is_nan(y):  # nothing near the feet: a street far above or below them?
				y = road.call("height_at", c.position.x, c.position.z)
			seen += 1
			sunk += int(not is_nan(y) and absf(c.position.y - y) > 0.5)
	_check("%d Leute auf dem Gehweg, %d daneben" % [seen, sunk], sunk <= seen / 20)


## Every guest starts with a car of its own game beside the figure: away with it, and on foot to
## the door [param goal] in steps the server accepts.
func _to_the_door(goal: Vector2) -> void:
	var drive := root.find_child("DriveController", true, false)
	var parked: Node3D = drive.get("parked")
	if parked != null:
		drive.set("parked", null)
		parked.queue_free()
	for _k: int in 40:
		var me: Vector3 = _modes().get("avatar").position
		var way := goal - Vector2(me.x, me.z)
		if way.length() < 0.2:
			return
		var step := way.limit_length(0.5)
		_modes().call("put", Vector2(me.x + step.x, me.z + step.y), 0.0, FUSS)
		await create_timer(0.4).timeout


func _drive_and_leave() -> void:
	Input.action_press(&"car_forward")
	await create_timer(2.0).timeout
	Input.action_release(&"car_forward")
	await create_timer(3.0).timeout
	await _shot("3_gefahren")
	_modes().call("leave_car")
	await create_timer(1.0).timeout
	_mark("steht")
	await _for("gesehen")


func _stay(other: String) -> void:
	_check("steht zu Fuß da", _modes().get("avatar") != null)
	await _for("steht")
	await create_timer(3.0).timeout
	var parked := root.find_child("RemoteParkedCars", true, false)
	var there := false
	for car: Node3D in parked.get_children():
		there = there or str((car.get_meta(&"look") as Dictionary).get("typ", "")) == _typ
		_look_at(car.position)
	_check("sieht das abgestellte Auto von " + other, there)
	await create_timer(1.0).timeout
	await _shot("4_abgestellt")
	_check("Original weiter aus dem Verkehr", not _seen())
	_mark("gesehen")
	for k: int in BACK_S:
		await create_timer(1.0).timeout
		if _seen():
			print("NEHMEN %s: Original nach %d s zurück im Verkehr" % [_name, k + 1])
			return
	_check("Original kommt zurück", false)


## Names the cars around [param me], also those nobody sees.
func _near(me: Vector3) -> void:
	var traffic: Node = root.find_child("TrafficMirror", true, false).get("life").get("vehicles")
	for car: Node3D in traffic.get("vehicles"):
		var far := car.position.distance_to(me)
		if far < 12.0 or car.name == _car:
			var seen := "sichtbar" if car.visible else "unsichtbar"
			print("NEHMEN %s: %s %s %.1f m" % [_name, car.name, seen, far])


func _original() -> Node3D:
	var traffic: Node = root.find_child("TrafficMirror", true, false).get("life").get("vehicles")
	return traffic.get_node(_car)


func _look_at(at: Vector3) -> void:
	var me: Node3D = _modes().get("avatar")
	if me != null:
		me.get("camera").set("yaw", atan2(at.x - me.position.x, at.z - me.position.z))


## What the player sees, when there is a window.
func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(960, 540)
	image.save_jpg("%s%s_%s.jpg" % [DIR, _name, label], 0.8)


## Whether this game shows the original among the traffic.
func _seen() -> bool:
	var traffic: Node = root.find_child("TrafficMirror", true, false).get("life").get("vehicles")
	var car: Node3D = traffic.get_node_or_null(_car)
	return car != null and car.visible and not car.is_queued_for_deletion()


func _active() -> bool:
	var mirror := root.find_child("TrafficMirror", true, false)
	return mirror != null and mirror.get("active")


func _modes() -> Node:
	return root.find_child("PlayerModeSwitch", true, false)


func _check(what: String, good: bool) -> void:
	print("NEHMEN %s %s: %s" % ["ok" if good else "FEHLER", _name, what])


func _mark(label: String) -> void:
	FileAccess.open(DIR + label, FileAccess.WRITE).store_string("1")


func _for(label: String) -> void:
	for _k: int in 900:
		if FileAccess.file_exists(DIR + label):
			return
		await create_timer(0.1).timeout
	print("NEHMEN FEHLER %s: wartet umsonst auf %s" % [_name, label])
