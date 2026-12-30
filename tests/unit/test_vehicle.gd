extends "res://tests/test_case.gd"
## Tests rund um vehicle (zusammengelegt aus 2 Dateien).

# --- vehicle_lights ------------------------------------------------
# Tests for VehicleLights: the ground lights and the headlights of the AI cars.

## Tolerance for positions and axes.
const EPS: float = 0.01
## Sample car position in the world.
const POS := Vector3(1.0, 0.0, 2.0)
## Number of headlights per light quality, as in [constant VehicleLights.SPOT_COUNTS].
const BUDGETS := [0, 2, 4, 6]


## The beam volume starts at the lamps and reaches a little below the road.
func test_volume_local() -> void:
	var t := VehicleBeamVolumes.volume_local(2.0)
	var size := VehicleBeamVolumes.SIZE
	assert_almost_eq(t.origin.z, 2.0 + size.z * 0.5, EPS, "Rueckseite an den Lampen")
	assert_almost_eq(t.origin.x, 0.0, EPS, "mittig vor dem Auto")
	assert_almost_eq(t.origin.y - size.y * 0.5, -VehicleBeamVolumes.DROP, EPS, "unter die Strasse")
	assert_almost_eq(t.basis.x.length(), size.x, EPS, "Breite")
	assert_almost_eq(t.basis.y.length(), size.y, EPS, "Hoehe")


## Turned with the car, the volume stays rigidly in front of it.
func test_volume_follows_car() -> void:
	var car := Transform3D(Basis(Vector3.UP, PI * 0.5), POS)
	var world := car * VehicleBeamVolumes.volume_local(2.0)
	var ahead: float = 2.0 + VehicleBeamVolumes.SIZE.z * 0.5
	assert_almost_eq(world.origin.x, POS.x + ahead, EPS, "Licht folgt der Drehung")
	assert_almost_eq(world.origin.z, POS.z, EPS, "nicht seitlich versetzt")


## The tail light spot lies 2.75 m behind the car center and is 2 x 1.5 m.
func test_rear_local() -> void:
	var t := VehicleLights.rear_local()
	var middle := VehicleLights.HALF_CAR_LENGTH + VehicleLights.REAR_LENGTH * 0.5
	assert_almost_eq(t.origin.z, -middle, EPS, "Fleck hinter dem Auto")
	assert_almost_eq(t.origin.y, VehicleLights.BEAM_Y, EPS, "Fleck auf der Fahrbahn")
	assert_almost_eq(t.basis.x.length(), VehicleLights.REAR_WIDTH, EPS, "Breite des Flecks")
	assert_almost_eq(t.basis.z.length(), VehicleLights.REAR_LENGTH, EPS, "Laenge des Flecks")


## Lamp layout from the model: half spacing and front; defaults without lamps.
func test_lamp_layout() -> void:
	var lamps: Array[Vector3] = [Vector3(-0.7, 0.6, 2.1), Vector3(0.7, 0.6, 2.1)]
	var l := VehicleLights.lamp_layout(lamps)
	assert_almost_eq(l.x, 0.7, EPS, "halber Lampenabstand")
	assert_almost_eq(l.y, 2.1, EPS, "Lampen vorn")
	var none: Array[Vector3] = []
	var d := VehicleLights.lamp_layout(none)
	assert_almost_eq(d.x, VehicleLights.LAMP_HALF, EPS, "Standardabstand")
	assert_almost_eq(d.y, VehicleLights.LAMP_FRONT, EPS, "Standard vorn")


## The tail light energy: 1 in normal operation, more when decelerating.
func test_rear_energy() -> void:
	assert_eq(VehicleLights.rear_energy(false), VehicleLights.PLAIN_ENERGY)
	assert_eq(VehicleLights.rear_energy(true), VehicleLights.BRAKE_FACTOR)


## The real headlight shines forward and slightly down onto the road.
func test_spot_shine() -> void:
	var shine := VehicleLights.spot_shine()
	assert_true(shine.z > 0.99, "leuchtet nach vorn")
	assert_true(shine.y < 0.0, "leicht nach unten")
	assert_almost_eq(shine.x, 0.0, EPS, "nicht seitlich")


## The number of real headlights follows the levels; outside the level it stays put.
func test_spot_budget_for() -> void:
	for quality: int in range(BUDGETS.size()):
		assert_eq(VehicleLights.spot_budget_for(quality), int(BUDGETS[quality]))
	assert_eq(VehicleLights.spot_budget_for(-1), 0)
	assert_eq(VehicleLights.spot_budget_for(9), int(BUDGETS[BUDGETS.size() - 1]))


## Summary: beam and spot position, tail light energy, headlight axis
## and headlight count. Assigning the headlights to the cars nearest the camera
## is checked by the night-drive screenshot.

# --- vehicle_lights_freed ------------------------------------------
# Removed cars (world start, takeover by the player) don't disturb the headlights.


func _lights() -> VehicleLights:
	var lights := VehicleLights.new()
	lights._assigned = [null]
	lights._next = [null]
	lights._switching = [false] as Array[bool]
	return lights


func test_switching_to_a_removed_car() -> void:
	var lights := _lights()
	var spot := SpotLight3D.new()
	spot.light_energy = VehicleLights.SPOT_ENERGY
	var gone := Vehicle.new()
	lights._next[0] = gone
	lights._switching[0] = true
	gone.free()
	lights._fade_spot(spot, 0, 1.0)
	assert_false(lights._switching[0])
	assert_eq(typeof(lights._assigned[0]), TYPE_NIL)
	assert_false(spot.visible)
	spot.free()
	lights.free()


func test_assigned_car_disappears() -> void:
	var lights := _lights()
	var spot := SpotLight3D.new()
	var gone := Vehicle.new()
	lights._assigned[0] = gone
	gone.free()
	lights._fade_spot(spot, 0, 0.1)
	assert_eq(typeof(lights._assigned[0]), TYPE_NIL)
	assert_false(spot.visible)
	spot.free()
	lights.free()
