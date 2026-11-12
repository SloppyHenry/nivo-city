class_name DogMotion
extends RefCounted
## Reine Bewegungsregeln eines Hündchens an der Leine.
##
## Alle Positionen liegen in der xz-Ebene als [Vector2] (x, y = z-Richtung).

## Maximale Leinenlänge in Metern.
const LEASH_MAX: float = 1.6

## Zielabstand des Hundes: vor und seitlich vom Besitzer.
const AHEAD: float = 0.5
const SIDE: float = 0.55

## Faktor für die erlaubte Hundegeschwindigkeit gegenüber dem Besitzer.
const SPEED_FACTOR: float = 1.4

## Mindesttempo des Besitzers; darunter zieht der Hund trotzdem mit.
const MIN_SPEED: float = 0.0
const IDLE_PACE: float = 0.5

## Beinschwingung und Schrittfrequenz.
const LEG_SWING: float = 0.8
const STRIDE_PER_METER: float = 5.0


## Ziel des Hundes: voraus und seitlich rechts vom Besitzer.
static func goal(owner_pos: Vector2, heading: Vector2) -> Vector2:
	var beside: Vector2 = Vector2(heading.y, -heading.x) * SIDE
	return owner_pos + heading * AHEAD + beside


## Schritt des Hundes: begrenzte Geschwindigkeit, dann Leinenlänge.
static func step(
	dog: Vector2,
	goal_pos: Vector2,
	owner_pos: Vector2,
	owner_speed: float,
	delta: float
) -> Vector2:
	var pace: float = maxf(owner_speed, IDLE_PACE) * SPEED_FACTOR * delta
	var pos: Vector2 = dog.move_toward(goal_pos, pace)
	if pos.distance_to(owner_pos) > LEASH_MAX:
		pos = owner_pos + (pos - owner_pos).normalized() * LEASH_MAX
	return pos


## Beinwinkel in Abhängigkeit der Laufphase; hinten gegenläufig zu vorne.
static func leg_angle(phase: float, front: bool) -> float:
	var angle: float = sin(phase) * LEG_SWING
	if not front:
		return -angle
	return angle
