extends RefCounted
## Routes of the hitch driver: poses as functions of the elapsed time.
## Pure static functions without a Node – access via preload (no class_name,
## so drivers compile in -s mode).

## Route -> duration in seconds.
const ROUTE_SECONDS := {
	"stadt_orbit": 40.0,
	"strasse_flug": 40.0,
	"zoom": 30.0,
	"auto": 60.0,
	"still": 30.0,
}

## Pose of the route "still": start values of the DebugCamera (target, yaw, pitch, distance).
const STILL_POSE := [Vector3(0.0, 3.0, 0.0), 0.679, 0.688, 86.6]

## stadt_orbit: one full turn around the city center per route.
const ORBIT_TARGET := Vector3(0.0, 10.0, 0.0)
const ORBIT_DISTANCE := 120.0
const ORBIT_PITCH := 0.5

## strasse_flug: straight through core and suburb at street level, looking along +x.
const STRASSE_FROM := Vector3(-380.0, 3.0, 0.0)
const STRASSE_TO := Vector3(380.0, 3.0, 0.0)
const STRASSE_YAW := -PI / 2.0
const STRASSE_PITCH := 0.12
const STRASSE_DISTANCE := 30.0

## zoom: distance 30 -> 380 -> 30 (triangle over the duration).
const ZOOM_TARGET := Vector3(0.0, 8.0, 0.0)
const ZOOM_YAW := 0.7
const ZOOM_PITCH := 0.5
const ZOOM_MIN := 30.0
const ZOOM_MAX := 380.0

## auto: fixed lap with the player car on grid streets (multiples of 44 m).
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


## Duration of route [route] in seconds; unknown -> 30.0.
static func seconds(route: String) -> float:
	return float(ROUTE_SECONDS.get(route, 30.0))


## true if the route drives the player car (the DriveController sets the camera).
static func is_auto(route: String) -> bool:
	return route == "auto"


## Pose of route [route] at time [t] (duration [dur] for normalization):
## [Vector3 target, yaw, pitch, distance]; unknown -> STILL_POSE with an error.
static func pose(route: String, t: float, dur: float) -> Array:
	match route:
		"stadt_orbit":
			return [ORBIT_TARGET, TAU * t / dur, ORBIT_PITCH, ORBIT_DISTANCE]
		"strasse_flug":
			var target := STRASSE_FROM.lerp(STRASSE_TO, clampf(t / dur, 0.0, 1.0))
			return [target, STRASSE_YAW, STRASSE_PITCH, STRASSE_DISTANCE]
		"zoom":
			var k := 1.0 - absf(2.0 * t / dur - 1.0)
			return [ZOOM_TARGET, ZOOM_YAW, ZOOM_PITCH, lerpf(ZOOM_MIN, ZOOM_MAX, k)]
		"still":
			return STILL_POSE
	push_error("Unbekannte Route: " + route)
	return STILL_POSE


## Start direction of the player car: from AUTO_START to the first waypoint.
static func auto_start_heading() -> float:
	var d: Vector2 = AUTO_WAYPOINTS[0] - AUTO_START
	return atan2(d.x, d.y)


## Takes over an AI car as the player car (DriveController.start) and puts it at
## AUTO_START; returns the car or null on error.
static func auto_spawn(scene: Node) -> Node:
	var drive: Node = scene.get_node_or_null("DriveController")
	var city: Node = scene.find_child("CityLife", true, false)
	if drive == null or city == null:
		push_error("Auto-Route: DriveController oder CityLife fehlt.")
		return null
	var vehicles: Array = city.get("vehicles").get("vehicles")
	if vehicles.is_empty():
		push_error("Auto-Route: keine KI-Autos in der Stadt.")
		return null
	drive.call("start", vehicles[0])
	var car: Node = drive.get("car")
	car.call("place", AUTO_START, auto_start_heading())
	print("AUTO START pos=", car.get("physics").get("position"))
	return car


## One frame of the autopilot (like drive_driver.gd): gas, steer, brake toward
## waypoint [wi]; returns the new waypoint index.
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


## Releases the player car (the DebugCamera becomes active again).
static func auto_release(scene: Node) -> void:
	var drive: Node = scene.get_node_or_null("DriveController")
	if drive != null:
		drive.call("release")
