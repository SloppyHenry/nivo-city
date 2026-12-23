class_name VehicleDriver
extends RefCounted
## Shared interface and constants of the AI driving logic (pure logic without
## nodes). The driving itself is in the [LaneDriver] (lane network). [Vehicle],
## [VehicleLights], [VehicleTraffic] and the [DriveController] only read
## position, height, facing, speed and brake light.

## Acceleration in m/s².
const ACCEL: float = 3.0
## Normal braking and base of the braking formula in m/s².
const DECEL: float = 4.5
## Vehicle length and half vehicle length in m.
const CAR_LENGTH: float = 4.0
const CAR_HALF_LENGTH: float = 2.0
## Minimum bumper-to-bumper distance in m.
const MIN_GAP: float = 2.5
## View range and corridor width for the car ahead (m).
const LEAD_RANGE: float = 18.0
const LEAD_WIDTH: float = 1.7
## Duration and speed threshold for standstill detection.
const STUCK_TIME: float = 5.0
const STUCK_SPEED: float = 0.1
## Standing this close behind the car ahead is a queue, not stuck (no ghosting through it).
const QUEUE_GAP: float = 2.0 * MIN_GAP
## Stop line before the lane end at lights and zebras: zebra gap, zebra and stop line
## ([StreetMarkings]).
const STOP_LINE_BACK: float = (
	StreetMarkings.STOP_GAP
	+ StreetMarkings.ZEBRA_LEN
	+ StreetMarkings.STOP_BACK
	+ StreetMarkings.STOP_DEPTH
)
## A front this far beyond the stop line counts as past it (clears the junction).
const PAST_LINE: float = 0.5
## Two cars closer than this (m) count as stacked on each other.
const TWIN_RADIUS: float = 0.5
## Threshold for "practically still".
const STOP_EPSILON: float = 0.05
## Safety distance on yellow in m.
const YELLOW_SAFETY: float = 1.0

## Der Ampel-Controller.
var traffic: TrafficLightController
## Der Zufallsgenerator dieses Autos.
var rng: RandomNumberGenerator
## Distance covered in the current piece (m).
var s: float = 0.0
## Aktuelles Tempo (m/s).
var speed: float = 0.0:
	get = read_speed
## True while the car decelerates: the target speed is below the current one.
var braking: bool = false:
	get = read_braking
## Wunschtempo (m/s).
var cruise: float = 0.0
## Standstill time in seconds.
var stuck: float = 0.0
## True if the car gets stuck in traffic and ignores the car ahead.
var ghost: bool = false:
	get = read_ghost
## Kennnummer dieses Autos.
var id: int = 0


func read_speed() -> float:
	return speed


func read_braking() -> bool:
	return braking


func read_ghost() -> bool:
	return ghost


## Vehicle center in the xz plane.
func position() -> Vector2:
	return Vector2.ZERO


## Height of the roadway under the car.
func height() -> float:
	return 0.0


## Facing (xz), normalized.
func heading() -> Vector2:
	return Vector2(0.0, 1.0)


## Heading for the car's pose (display only); may be smoothed, see [LaneDriver].
func display_heading() -> Vector2:
	return heading()


## One step with the free distance [lead_gap] to the car ahead (INF = free).
func update(_delta: float, _lead_gap: float) -> void:
	pass


## Target speed from the free bumper distance (braking formula).
func _brake_target(lead_gap: float) -> float:
	return sqrt(2.0 * DECEL * maxf(0.0, lead_gap - MIN_GAP))


## Free bumper distance to a vehicle ahead of me: INF if the other one
## isn't ahead of me, is farther than the view range or lies sideways outside the
## corridor; otherwise minus my vehicle length.
## Gap from car [param i] to car [param j]: of two stacked cars (closer than
## [constant TWIN_RADIUS]) the one with the higher index waits, so they come apart.
static func pair_gap(i: int, j: int, my_pos: Vector2, my_heading: Vector2, other: Vector2) -> float:
	if j < i and my_pos.distance_to(other) < TWIN_RADIUS:
		return -CAR_LENGTH
	return gap_to(my_pos, my_heading, other)


static func gap_to(my_pos: Vector2, my_heading: Vector2, other_pos: Vector2) -> float:
	var rel: Vector2 = other_pos - my_pos
	var ahead: float = rel.dot(my_heading)
	var side: float = absf(rel.dot(Vector2(-my_heading.y, my_heading.x)))
	if ahead <= 0.0 or ahead > LEAD_RANGE or side > LEAD_WIDTH:
		return INF
	return ahead - CAR_LENGTH
