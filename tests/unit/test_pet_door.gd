extends "res://tests/test_case.gd"
## F at the apartment door: the door comes first, the pet screen only for what is nearer and
## faced (the notice of the animal shelter hangs right beside the door).

const DOOR := Vector3.ZERO
const NOTICE := Vector3(1.2, 1.45, 0.0)


## Does F mean [param thing] for a figure at [param at] looking at [param look]?
static func _taken(at: Vector3, look: Vector3, thing: Vector3) -> bool:
	var yaw := atan2(look.x - at.x, look.z - at.z)
	var gap := Vector2(at.x - DOOR.x, at.z - DOOR.z).length()
	return PetHome.before_door(at, yaw, thing, PetHome.REACH, gap)


func test_the_door_comes_first() -> void:
	assert_false(_taken(Vector3(0, 0, 1.0), DOOR, NOTICE), "in front of the door")
	assert_false(_taken(Vector3(0.45, 0, 0.9), DOOR, NOTICE), "a little to the side")
	assert_false(_taken(Vector3(0, 0, 1.0), DOOR, Vector3(0.6, 0, 1.2)), "a pet beside it")


func test_the_notice_opens_the_pet_screen() -> void:
	assert_true(_taken(Vector3(1.2, 0, 1.1), NOTICE, NOTICE), "in front of the notice")
	var pet := Vector3(1.2, 0, 1.4)
	assert_true(_taken(Vector3(1.2, 0, 1.0), pet, pet), "a faced pet nearer than the door")


## The picture of the garage hangs 0.8 m beside the notice: F belongs to what is looked at.
func test_the_garage_picture_only_counts_when_faced() -> void:
	var picture := Vector3(WorkshopSpot.beside(4.0, 1.0), 1.5, 0.0)
	assert_eq(picture.x, WorkshopSpot.SIDE_M)
	assert_eq(WorkshopSpot.beside(1.0, 4.0), -WorkshopSpot.SIDE_M, "no wall on the right")
	assert_eq(WorkshopSpot.beside(1.6, 1.4), 1.6, "narrow room")
	for x: float in [1.2, 1.6, 2.0]:
		var at := Vector3(x, 0, 1.0)
		var reach := WorkshopSpot.REACH
		var facing := WorkshopSpot.FACING
		for look: Vector3 in [NOTICE, picture]:
			var yaw := atan2(look.x - at.x, look.z - at.z)
			var to := Vector2(picture.x - at.x, picture.z - at.z).normalized()
			var aimed := Vector2(sin(yaw), cos(yaw)).dot(to) >= facing
			assert_true(at.distance_to(Vector3(picture.x, 0, 0)) <= reach)
			assert_eq(aimed, look == picture, "from x %.1f" % x)


func test_away_from_the_door_a_pet_need_not_be_faced() -> void:
	var at := Vector3(3.0, 0, 3.0)
	assert_true(_taken(at, at + Vector3.BACK, at + Vector3.FORWARD), "behind the figure")
