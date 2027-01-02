class_name CitizenReact
extends RefCounted
## Reaction codes of a person as the crowd sim decides them (Rust `crowd_react`, state
## value 25, low five bits of the guest's reaction byte): shown by [CitizenBody.react].

const NONE := 0
## Turns the head toward something and walks on.
const LOOK := 1
## Stands around an accident and looks.
const GAWK := 2
## Holds the phone up and films.
const FILM := 3
## Shakes a fist (near miss, racing car).
const SHOUT := 4
## Runs off from a car coming at them.
const FLEE := 5
## Jumps with fright.
const STARTLE := 6
## Plays the guitar in the street.
const PLAY := 7
## Frightened and getting out of the way (Rust `crowd_dodge`): noticing the danger, hopping
## aside, backing off, diving with a roll, running; pushed or punched by a player.
const SCARED := 8
const HOP := 9
const BACK := 10
const ROLL := 11
const RUN := 12
const STAGGER := 13
## Waves an arm for help or a ride.
const HAIL := 14
## Walks unsteadily after a night at the pub.
const DRUNK := 15
## Smokes in front of a pub or club ([CigaretteProp]).
const SMOKE := 16
## In the water (Rust `crowd_water`, shown by [CitizenSwim]): falling in and going under,
## swimming, climbing out.
const FALL := 17
const SWIM := 18
const ASHORE := 19
## Clip and playback speed while getting out of the way in the V2 body; as long as the
## movement of the simulation lasts (s, Rust `crowd_dodge::way`).
const DODGE_CLIPS := {
	HOP: ["Jump", 1.8, 0.45],
	BACK: ["Walk", -2.2, 0.5],
	ROLL: ["Roll", 1.7, 0.75],
	RUN: ["Run", 1.5, 0.75],
	STAGGER: ["RecieveHit", 1.2, 0.6],
}
## Sideways lean of an unsteady walk (rad).
const DRUNK_LEAN := 0.13
## Head turn at most (rad) while walking or standing.
const HEAD_MAX := 1.1


## Head turn for the display: [param turn] relative to the body (rad), limited.
static func head_turn(code: int, turn: float) -> float:
	if code in [NONE, PLAY, DRUNK, SMOKE, FALL, SWIM, ASHORE] or frightened(code):
		return 0.0
	return clampf(wrapf(turn, -PI, PI), -HEAD_MAX, HEAD_MAX)


## Sideways lean (rad) of the body right now; [param phase] differs per person.
static func lean(code: int, phase: float) -> float:
	return sin(Time.get_ticks_msec() * 0.002 + phase) * DRUNK_LEAN if code == DRUNK else 0.0


## Whether someone with this reaction shows a frightened face ([CitizenFright]).
static func frightened(code: int) -> bool:
	return code in [FLEE, STARTLE, FALL] or (code >= SCARED and code <= STAGGER)


## Code and head turn (rad) from the guest's reaction byte (flags >> 8).
static func from_byte(act: int) -> Vector2:
	var code := act & 31
	var turn := wrapf(float(act >> 5) * TAU / 8.0, -PI, PI)
	return Vector2(code, turn)
