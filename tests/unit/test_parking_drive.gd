extends "res://tests/test_case.gd"
## Cars on the levels of a car park: the way up the ramps, what others see and where a parked
## car stands after loading ([RoadHeight], [SwimRules], [OwnCarRules]).

const World := preload("res://tests/unit/test_parking_world.gd")
const GARAGES: Dictionary[String, Array] = {
	"parken/park_garage_multi": [0.05, 14.05],
	"parken/park_garage_modern_nivo": [0.05, 10.55],
	"parken/park_underground_entry": [0.05, -7.45],
}
const CELL := 0.5
## Half width of the way a car needs, looked at in both directions (m).
const HALF := Vector2(1.0, 1.0)


func _clean() -> void:
	var none: Array[GlbPlacement] = []
	ParkingDecks.raise(null, none)
	GroundOpenings.use_buildings(none)


## From the street through the entrance to the highest or lowest level: a way exists on which
## the road height under the wheels changes gently and no wall is touched.
func test_cars_get_to_every_level() -> void:
	if not ClassDB.class_exists(ParkingDecks.NATIVE):
		return
	for key: String in GARAGES:
		var made: Array = World._raise(key)
		var solids: SolidWorld = made[0]
		var xf: Transform3D = (made[1] as Array[GlbPlacement])[0].transform
		var levels := _drive_everywhere(solids, xf, float(GARAGES[key][0]))
		var goal: float = GARAGES[key][1]
		var there := levels.any(func(y: float) -> bool: return absf(y - goal) < 0.1)
		assert_true(there, "%s: level %.2f, reached %s" % [key, goal, levels])
		_clean()


## Heights (model frame, on 10 cm) with at least 100 m² that a car reaches from the entrance.
func _drive_everywhere(solids: SolidWorld, xf: Transform3D, start: float) -> Array[float]:
	var road := RoadHeight.new()
	road.use_surfaces({})
	var seen := {}
	var area := {}
	var queue: Array[Vector3] = []
	for x: int in range(-60, 61):
		for z: int in range(-32, 33):
			var p := xf * Vector3(x * CELL, start, z * CELL)
			var y := road.height_at(p.x, p.z, p.y)
			if absf(z * CELL) > 11.0 and absf(y - p.y) < 0.05 and _fits(solids, p, xf):
				queue.append(Vector3(x, y, z))
	while not queue.is_empty():
		var c: Vector3 = queue.pop_back()
		var key := Vector3i(int(c.x), roundi((c.y - xf.origin.y) * 1.0), int(c.z))
		if seen.has(key):
			continue
		seen[key] = true
		var level := snappedf(c.y - xf.origin.y, 0.05)
		area[level] = float(area.get(level, 0.0)) + CELL * CELL
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q := Vector3(c.x + step.x, 0.0, c.z + step.y)
			var p := xf * Vector3(q.x * CELL, 0.0, q.z * CELL)
			var y := road.height_at(p.x, p.z, c.y)
			if is_nan(y) or absf(y - c.y) > 0.2:
				continue
			if _fits(solids, Vector3(p.x, y, p.z), xf):
				queue.append(Vector3(q.x, y, q.z))
	var out: Array[float] = []
	for level: float in area:
		if area[level] > 100.0:
			out.append(level)
	return out


func _fits(solids: SolidWorld, p: Vector3, xf: Transform3D) -> bool:
	return solids.bump(Vector3(p.x, p.z, xf.basis.get_euler().y), HALF, p.y).is_empty()


## Two cars at the same place on different levels: the reported height decides, not the roof.
func test_others_see_the_car_on_its_level() -> void:
	if not ClassDB.class_exists(ParkingDecks.NATIVE):
		return
	World._raise("parken/park_garage_multi")
	var p := World._placed("parken/park_garage_multi").transform * Vector3(0.0, 0.0, -4.0)
	var y := World.AT.y + 3.55
	var at := Vector2(p.x, p.z)
	var player := PlayerRecord.new()
	var auto := PlayerModeSwitch.Mode.AUTO
	SwimRules.move(player, {"yaw": 0.0, "haltung": 0, "hoehe": y}, at, auto, 1.0)
	var fields := SwimRules.entry_fields(player)
	assert_true(absf(float(fields.get("hoehe", 0.0)) - y) < 0.02, str(fields))
	var road := RoadHeight.new()
	road.use_surfaces({})
	var pose := CarPose.solve(road, at, 0.0, float(fields["hoehe"]))
	assert_true(absf(pose.x - y) < 0.1, "stands at %.2f" % pose.x)
	SwimRules.move(player, {"yaw": 0.0, "haltung": 0, "hoehe": y}, at * 9.0, auto, 2.0)
	assert_false(SwimRules.entry_fields(player).has("hoehe"), "on the street no height is sent")
	_clean()


func test_a_parked_car_keeps_its_level() -> void:
	if not ClassDB.class_exists(ParkingDecks.NATIVE) or not OwnCarRules.available():
		return
	World._raise("parken/park_garage_multi")
	var p := World._placed("parken/park_garage_multi").transform * Vector3(0.0, 0.0, -4.0)
	var at := Vector2(p.x, p.z)
	var life: Dictionary = OwnCarRules.settle_parked({}, Vector3.ZERO, 1).get("leben", {})
	life = OwnCarRules.board(life, Vector2.ZERO, 2)["leben"]
	var result := OwnCarRules.park_at(life, at, 0.5, at, 3)
	assert_eq(str(result["fehler"]), "")
	OwnCarRules.set_level(result, World.AT.y + 7.05)
	# Through the rules once more, as with every later change of the save.
	life = OwnCarRules.settle_parked(result["leben"], Vector3.ZERO, 4)["leben"]
	var spot := OwnCarRules.parked_spot(life)
	assert_true(absf(float(spot.get("hoehe", 0.0)) - World.AT.y - 7.05) < 0.02, str(spot))
	_clean()
	assert_false(OwnCarRules.parked_spot(life).has("hoehe"), "no car park there any more")


## What the running game reports while the player drives and walks ([GameSetup]).
func test_the_height_of_the_driven_car_is_reported() -> void:
	var modes := PlayerModeSwitch.new()
	var drive := DriveController.new()
	drive.car = PlayerCar.new()
	drive.car.position.y = 7.05
	modes.mode = PlayerModeSwitch.Mode.AUTO
	var driven := GameSetup._driven(modes, drive)
	var fields := MovementExtras.of(null, driven)
	assert_true(absf(float(fields.get("hoehe", 0.0)) - 7.05) < 0.001, str(fields))
	modes.mode = PlayerModeSwitch.Mode.FUSS
	assert_true(GameSetup._driven(modes, drive) == null, "on foot the car stays out of it")
	assert_true(MovementExtras.of(null, null).is_empty())
	drive.car.free()
	drive.free()
	modes.free()
