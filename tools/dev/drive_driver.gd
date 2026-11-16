extends SceneTree
## W2.6-Fahrtest: Das Spielerauto fährt vom Stadtraster über die Velabrücke
## (A1 über die Vela) die Kronserpentine hinauf; Screenshots an den Schlüssel-
## stellen nach .gyro_tmp/shots/w2_drive_*.png.

## Startpunkt auf einer Rasterkreuzung (x=32, z=428 sind Straßenlinien).
const START := Vector2(32.0, 428.0)
## Wegpunkte: Raster-Nordkante -> A1 östlich der Vela -> Velabrücke ->
## westlich der Vela -> Kronserpentine bis oben.
const WAYPOINTS: Array[Vector2] = [
	Vector2(32.0, 470.0),
	Vector2(-100.0, 700.0),
	Vector2(-350.0, 950.0),
	Vector2(-600.0, 1250.0),
	Vector2(-700.0, 1450.0),
	Vector2(-909.8, 1463.7),
	Vector2(-1012.5, 1474.6),
	Vector2(-1104.0, 1484.0),
	Vector2(-1200.8, 1511.9),
	Vector2(-1281.6, 1541.3),
	Vector2(-1366.3, 1589.7),
	Vector2(-1550.0, 1560.0),
	Vector2(-1700.0, 1500.0),
	Vector2(-1857.5, 1437.5),
	Vector2(-2000.0, 1350.0),
	Vector2(-1896.9, 1204.2),
	Vector2(-2152.6, 1076.2),
	Vector2(-2160.2, 971.0),
	Vector2(-2241.9, 791.9),
	Vector2(-2429.3, 777.5),
	Vector2(-2587.8, 852.2),
	Vector2(-2700.0, 950.0),
]
## Screenshot-Positionen: Name -> Ort; gespeichert, sobald das Auto nah ist.
const SHOT_POINTS := {
	"w2_drive_grid": Vector2(32.0, 445.0),
	"w2_drive_bridge": Vector2(-1104.0, 1484.0),
	"w2_drive_west": Vector2(-1300.0, 1530.0),
	"w2_drive_serpentine": Vector2(-2000.0, 1350.0),
	"w2_drive_top": Vector2(-2700.0, 950.0),
}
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
	if _wi >= WAYPOINTS.size() or _f > MAX_FRAMES:
		print("DRIVE ENDE pos=", _car.physics.position, " y=", _car.position.y, " f=", _f)
		return true
	return false


## Spielerauto über den DriveController übernehmen (hängt Gelände und Korridor
## selbst ein) und an den Startpunkt setzen.
func _spawn() -> void:
	var drive: Node = current_scene.get_node_or_null("DriveController")
	var city: Node = current_scene.find_child("City", true, false)
	if drive == null or city == null:
		print("DRIVE FEHLER: DriveController oder City fehlt.")
		return
	var vehicles: Array = city.vehicles.vehicles
	if vehicles.is_empty():
		print("DRIVE FEHLER: keine KI-Autos in der Stadt.")
		return
	drive._start(vehicles[0])
	_car = drive.car
	var d: Vector2 = WAYPOINTS[0] - START
	_car.place(START, atan2(d.x, d.y))
	print("DRIVE START pos=", _car.physics.position, " y=", _car.position.y)


## Einfache Wegpunkt-Autopilot: Gas geben, zum nächsten Wegpunkt lenken.
func _autopilot() -> void:
	if _wi >= WAYPOINTS.size():
		return
	var target: Vector2 = WAYPOINTS[_wi]
	var d: Vector2 = target - _car.physics.position
	if d.length() < WAYPOINT_RADIUS:
		_wi += 1
		if _wi >= WAYPOINTS.size():
			return
		target = WAYPOINTS[_wi]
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
	for name: String in SHOT_POINTS:
		if _shots.has(name):
			continue
		var p: Vector2 = SHOT_POINTS[name]
		if _car.physics.position.distance_to(p) < SHOT_RADIUS:
			var img := root.get_texture().get_image() if root.get_texture() != null else null
			if img != null:
				img.save_png(".gyro_tmp/shots/%s.png" % name)
				_shots[name] = true
				print("SHOT ", name, " pos=", _car.physics.position, " y=", _car.position.y)
