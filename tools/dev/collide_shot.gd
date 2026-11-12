extends SceneTree
## Kollisions-Treiber: übernimmt ein Auto, fährt voraus und prüft, ob das
## Spielerauto vor anderen Autos und Bürger:innen hält.

const SHOT_DIR: String = ".gyro_tmp/shots/"
## Frame, ab dem ein Auto übernommen wird; Gas gibt es dauerhaft.
const TAKE_FRAME: int = 60
## Frames für den ersten und den letzten Screenshot.
const FIRST_SHOT: int = 150
const LAST_SHOT: int = 420
## Protokoll alle 60 Frames.
const LOG_EVERY: int = 60
## Anfangswert für „kein Hindernis gefunden”.
const NO_HIT: float = 999.0

var _frames: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


## Ein Frame: übernehmen, Gas, protokollieren, Screenshots.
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


## Übernimmt das mittlere Auto, sonst das erste Auto der Stadt.
func _take(drive: Node) -> void:
	drive._take_center()
	if drive.car == null:
		var city: Node = current_scene.find_child("City", true, false)
		drive._start(city.vehicles.vehicles[0])


## Kleinster Abstand des Spielerautos zu einem Auto oder einer Person in m.
func _nearest(drive: Node) -> float:
	var city: Node = current_scene.find_child("City", true, false)
	var best: float = NO_HIT
	for v: Node in city.vehicles.vehicles:
		best = minf(best, drive.car.position.distance_to(v.position))
	for c: Node in city.citizens.citizens:
		best = minf(best, drive.car.position.distance_to(c.position))
	return best


## Position, Tempo und nächster Abstand alle 60 Frames.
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


## Screenshots und Abschlussprotokoll.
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
