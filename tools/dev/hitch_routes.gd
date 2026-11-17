extends RefCounted
## Routen des Hitch-Treibers (T0.2): Posen als Funktionen der verstrichenen Zeit.
## Reine statische Funktionen ohne Node – Zugriff per preload (kein class_name,
## damit Treiber im -s-Modus kompilieren).

## Route -> Dauer in Sekunden.
const ROUTE_SECONDS := {
	"stadt_orbit": 40.0,
	"strasse_flug": 40.0,
	"rand_flug": 60.0,
	"zoom": 30.0,
	"auto": 60.0,
	"still": 30.0,
}

## Pose der Route "still": Startwerte der DebugCamera (target, yaw, pitch, distance).
const STILL_POSE := [Vector3(0.0, 3.0, 0.0), 0.679, 0.688, 86.6]

## stadt_orbit: eine volle Drehung um die Stadtmitte je Route.
const ORBIT_TARGET := Vector3(0.0, 10.0, 0.0)
const ORBIT_DISTANCE := 120.0
const ORBIT_PITCH := 0.5

## strasse_flug: quer durch Kern und Vorort auf Straßenniveau, Blick entlang +x.
const STRASSE_FROM := Vector3(-380.0, 3.0, 0.0)
const STRASSE_TO := Vector3(380.0, 3.0, 0.0)
const STRASSE_YAW := -PI / 2.0
const STRASSE_PITCH := 0.12
const STRASSE_DISTANCE := 30.0

## rand_flug: vom Rasterrand weit hinaus über viele 256-m-Kacheln und zurück.
const RAND_NEAR_X := 400.0
const RAND_FAR_X := 2400.0
const RAND_TARGET_Y := 60.0
const RAND_DISTANCE := 100.0
const RAND_PITCH := 0.5

## zoom: Abstand 30 -> 380 -> 30 (Dreieck über die Dauer).
const ZOOM_TARGET := Vector3(0.0, 8.0, 0.0)
const ZOOM_YAW := 0.7
const ZOOM_PITCH := 0.5
const ZOOM_MIN := 30.0
const ZOOM_MAX := 380.0

## auto: feste Runde mit dem Spielerauto auf Raster-Straßen (Vielfache von 44 m).
const AUTO_START := Vector2(-352.0, 0.0)
const AUTO_WAYPOINTS: Array[Vector2] = [
	Vector2(352.0, 0.0),
	Vector2(352.0, -176.0),
	Vector2(0.0, -176.0),
	Vector2(0.0, 0.0),
]
const AUTO_WAYPOINT_RADIUS := 15.0


## Alle Routennamen.
static func route_names() -> Array[String]:
	var names: Array[String] = []
	for route: String in ROUTE_SECONDS.keys():
		names.append(route)
	return names


## Dauer der Route [route] in Sekunden; unbekannt -> 30.0.
static func seconds(route: String) -> float:
	return float(ROUTE_SECONDS.get(route, 30.0))


## true, wenn die Route das Spielerauto fährt (Kamera stellt der DriveController).
static func is_auto(route: String) -> bool:
	return route == "auto"


## Pose der Route [route] zur Zeit [t] (Dauer [dur] für die Normierung):
## [Vector3 target, yaw, pitch, distance]; unbekannt -> STILL_POSE mit Fehler.
static func pose(route: String, t: float, dur: float) -> Array:
	match route:
		"stadt_orbit":
			return [ORBIT_TARGET, TAU * t / dur, ORBIT_PITCH, ORBIT_DISTANCE]
		"strasse_flug":
			var target := STRASSE_FROM.lerp(STRASSE_TO, clampf(t / dur, 0.0, 1.0))
			return [target, STRASSE_YAW, STRASSE_PITCH, STRASSE_DISTANCE]
		"rand_flug":
			var half := dur * 0.5
			var x := RAND_NEAR_X
			var yaw := -PI / 2.0
			if t < half:
				x = lerpf(RAND_NEAR_X, RAND_FAR_X, t / half)
			else:
				x = lerpf(RAND_FAR_X, RAND_NEAR_X, (t - half) / half)
				yaw = PI / 2.0
			return [Vector3(x, RAND_TARGET_Y, 0.0), yaw, RAND_PITCH, RAND_DISTANCE]
		"zoom":
			var k := 1.0 - absf(2.0 * t / dur - 1.0)
			return [ZOOM_TARGET, ZOOM_YAW, ZOOM_PITCH, lerpf(ZOOM_MIN, ZOOM_MAX, k)]
		"still":
			return STILL_POSE
	push_error("Unbekannte Route: " + route)
	return STILL_POSE


## Startrichtung des Spielerautos: von AUTO_START auf den ersten Wegpunkt.
static func auto_start_heading() -> float:
	var d: Vector2 = AUTO_WAYPOINTS[0] - AUTO_START
	return atan2(d.x, d.y)


## Übernimmt ein KI-Auto als Spielerauto (DriveController._start) und setzt es auf
## AUTO_START; liefert das Auto oder null bei Fehler.
static func auto_spawn(scene: Node) -> Node:
	var drive: Node = scene.get_node_or_null("DriveController")
	var city: Node = scene.find_child("City", true, false)
	if drive == null or city == null:
		push_error("Auto-Route: DriveController oder City fehlt.")
		return null
	var vehicles: Array = city.get("vehicles").get("vehicles")
	if vehicles.is_empty():
		push_error("Auto-Route: keine KI-Autos in der Stadt.")
		return null
	drive.call("_start", vehicles[0])
	var car: Node = drive.get("car")
	car.call("place", AUTO_START, auto_start_heading())
	print("AUTO START pos=", car.get("physics").get("position"))
	return car


## Ein Frame des Auto-Piloten (wie drive_driver.gd): Gas, lenken, bremsen zum
## Wegpunkt [wi]; liefert den neuen Wegpunkt-Index.
static func auto_pilot(car: Node, wi: int) -> int:
	if car == null or wi >= AUTO_WAYPOINTS.size():
		return wi
	var pos: Vector2 = car.get("physics").get("position")
	var target: Vector2 = AUTO_WAYPOINTS[wi]
	var d: Vector2 = target - pos
	if d.length() < AUTO_WAYPOINT_RADIUS:
		wi += 1
		if wi >= AUTO_WAYPOINTS.size():
			Input.action_release("car_forward")
			return wi
		target = AUTO_WAYPOINTS[wi]
		d = target - pos
	var diff := wrapf(atan2(d.x, d.y) - car.get("physics").get("yaw"), -PI, PI)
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
	return wi


## Gibt das Spielerauto frei (DebugCamera wird wieder aktiv).
static func auto_release(scene: Node) -> void:
	var drive: Node = scene.get_node_or_null("DriveController")
	if drive != null:
		drive.call("release")
