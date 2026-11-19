extends SceneTree
## Fahrtest (E4 S3.4): Ein KI-Auto wird per DriveController übernommen und
## fährt mit Autopilot eine Route über das Spurnetz; Screenshots nach
## .gyro_tmp/shots/e4_fahren_*.png.

## Route: Das übernommene KI-Auto fährt die Spuren weiter, die sein Router
## gewählt hätte (etwa [constant ROUTE_M] m), Wegpunkte alle 10 m. Bilder am
## Start, nach einem und zwei Dritteln und am Ende (e4_fahren_*.png).
const ROUTE_M := 900.0
var _waypoints: Array[Vector2] = []
var _shot_points := {}
## Abstand zum Wegpunkt, bei dem der nächste angesteuert wird (m).
const WAYPOINT_RADIUS: float = 15.0
## Abstand zur Shot-Position (m).
const SHOT_RADIUS: float = 30.0
## Maximale Frames als Abbruchgrenze.
const MAX_FRAMES: int = 12000

var _f: int = 0
var _wi: int = 0
## Das Spielerauto als Node: statische Typen kompilieren im -s-Modus vor den
## Autoloads (Settings) und schlagen fehl — deshalb dynamisch wie im alten Driver.
var _car: Node = null
var _shots: Dictionary = {}


func _initialize() -> void:
	Engine.time_scale = 5.0
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 60:
		_spawn()
	if _car == null:
		return false
	_autopilot()
	_take_shots()
	if _f % 240 == 0:
		print(
			"DRIVE f=",
			_f,
			" wi=",
			_wi,
			" pos=",
			_car.physics.position,
			" y=",
			snappedf(_car.position.y, 0.1),
			" pitch=",
			snappedf(_car.rotation.x, 0.01),
			" speed=",
			snappedf(_car.physics.speed, 1.0)
		)
	if _wi >= _waypoints.size() or _f > MAX_FRAMES:
		print("DRIVE ENDE pos=", _car.physics.position, " y=", _car.position.y, " f=", _f)
		return true
	return false


## Spielerauto über den DriveController übernehmen (hängt Gelände und Korridor
## selbst ein) und an den Startpunkt setzen.
func _spawn() -> void:
	var drive: Node = current_scene.get_node_or_null("DriveController")
	var city: Node = current_scene.find_child("CityLife", true, false)
	if drive == null or city == null:
		print("DRIVE FEHLER: DriveController oder CityLife fehlt.")
		return
	var vehicles: Array = city.vehicles.vehicles
	if vehicles.is_empty():
		print("DRIVE FEHLER: keine KI-Autos in der Stadt.")
		return
	_plan_route(city, vehicles[0].driver)
	drive._start(vehicles[0])
	_car = drive.car
	print("DRIVE START pos=", _car.physics.position, " y=", _car.position.y)


## Einfache Wegpunkt-Autopilot: Gas geben, zum nächsten Wegpunkt lenken.
func _autopilot() -> void:
	if _wi >= _waypoints.size():
		return
	var target: Vector2 = _waypoints[_wi]
	var d: Vector2 = target - _car.physics.position
	if d.length() < WAYPOINT_RADIUS:
		_wi += 1
		if _wi >= _waypoints.size():
			return
		target = _waypoints[_wi]
		d = target - _car.physics.position
	var desired := atan2(d.x, d.y)
	var diff := wrapf(desired - _car.physics.yaw, -PI, PI)
	Input.action_press("car_forward")
	if diff > 0.04:
		Input.action_press("car_left")
		Input.action_release("car_right")
	elif diff < -0.04:
		Input.action_press("car_right")
		Input.action_release("car_left")
	else:
		Input.action_release("car_left")
		Input.action_release("car_right")
	if absf(diff) > 1.1:
		Input.action_press("car_brake")
	else:
		Input.action_release("car_brake")


## Screenshots an den Shot-Positionen speichern (jeder Name einmal).
func _take_shots() -> void:
	for name: String in _shot_points:
		if _shots.has(name):
			continue
		var p: Vector2 = _shot_points[name]
		if _car.physics.position.distance_to(p) < SHOT_RADIUS:
			var img := root.get_texture().get_image() if root.get_texture() != null else null
			if img != null:
				img.save_png(".gyro_tmp/shots/%s.png" % name)
				_shots[name] = true
				print("SHOT ", name, " pos=", _car.physics.position, " y=", _car.position.y)


## Wegpunkte aus den Spuren, die der Router ab dem Auto wählt.
func _plan_route(city: Node, driver: Object) -> void:
	var net: Object = city.get("lanes")
	var router: Object = city.get("router")
	var goal: int = router.get("goals")[0]
	var dist: PackedFloat32Array = router.call("distances", goal)
	var piece: int = driver.get("piece")
	var total := 0.0
	var pieces: Array = net.get("pieces")
	while total < ROUTE_M:
		var pts: PackedVector3Array = pieces[piece].get("points")
		for q: Vector3 in pts:
			var v := Vector2(q.x, q.z)
			if _waypoints.is_empty() or _waypoints[-1].distance_to(v) >= 10.0:
				_waypoints.append(v)
		total += float(pieces[piece].get("length"))
		var nxt: PackedInt32Array = pieces[piece].get("next")
		if nxt.is_empty():
			break
		var best: int = nxt[0]
		for o: int in nxt:
			if dist[o] < dist[best]:
				best = o
		piece = best
	var n := _waypoints.size()
	_shot_points = {
		"e4_fahren_start": _waypoints[mini(3, n - 1)],
		"e4_fahren_1": _waypoints[n / 3],
		"e4_fahren_2": _waypoints[2 * n / 3],
		"e4_fahren_ende": _waypoints[n - 1],
	}
	print("DRIVE ROUTE punkte=", n, " m=", total)
