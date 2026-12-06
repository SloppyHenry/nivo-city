extends SceneTree
## Collision driver: takes over a car, drives ahead and checks whether the
## player car stops in front of other cars and citizens.

const SHOT_DIR: String = ".tmp/shots/"
## Frame from which a car is taken over; gas is held permanently.
const TAKE_FRAME: int = 60
## Frames for the first and the last screenshot.
const FIRST_SHOT: int = 150
const LAST_SHOT: int = 420
## Log every 60 frames.
const LOG_EVERY: int = 60
## Initial value for "no obstacle found".
const NO_HIT: float = 999.0

var _frames: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


## One frame: take over, gas, log, screenshots.
func _process(_delta: float) -> bool:
	_frames += 1
	if current_scene == null:
		return false
	var drive: Node = current_scene.get_node_or_null("DriveController")
	if drive == null:
		return false
	if _frames == TAKE_FRAME:
		_take(drive)
		Input.action_press("car_forward")
	_log(drive)
	_shots(drive)
	return _frames > LAST_SHOT


## Takes over the middle car, otherwise the first car in the city.
func _take(drive: Node) -> void:
	drive.take_center()
	if drive.car == null:
		var city: Node = current_scene.find_child("City", true, false)
		drive.start(city.vehicles.vehicles[0])


## Smallest distance of the player car to a car or a person in m.
func _nearest(drive: Node) -> float:
	var city: Node = current_scene.find_child("City", true, false)
	var best: float = NO_HIT
	for v: Node in city.vehicles.vehicles:
		best = minf(best, drive.car.position.distance_to(v.position))
	for c: Node in city.citizens.citizens:
		best = minf(best, drive.car.position.distance_to(c.position))
	return best


## Position, speed and nearest distance every 60 frames.
func _log(drive: Node) -> void:
	if _frames % LOG_EVERY != 0:
		return
	print(
		(
			"FRAME %d pos %s speed %.2f nearest %.2f blockers %d/%d"
			% [
				_frames,
				drive.car.position,
				drive.car.physics.speed,
				_nearest(drive),
				drive.car.car_centers.size(),
				drive.car.ped_centers.size()
			]
		)
	)


## Screenshots and final log.
func _shots(drive: Node) -> void:
	if _frames == FIRST_SHOT:
		root.get_texture().get_image().save_png(SHOT_DIR + "collide1.png")
	if _frames == LAST_SHOT:
		print(
			(
				"END pos %s speed %.2f nearest %.2f"
				% [drive.car.position, drive.car.physics.speed, _nearest(drive)]
			)
		)
		root.get_texture().get_image().save_png(SHOT_DIR + "collide2.png")
