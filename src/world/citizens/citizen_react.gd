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
## Frightened and getting out of the way (Rust `crowd_dodge`): noticing the danger, hopping
## aside, backing off, diving with a roll, running; pushed or punched by a player.
const SCARED := 8
const HOP := 9
const BACK := 10
const ROLL := 11
const RUN := 12
const STAGGER := 13
## Clip and playback speed while getting out of the way in the V2 body; as long as the
## movement of the simulation lasts (s, Rust `crowd_dodge::way`).
const DODGE_CLIPS := {
	HOP: ["Jump", 1.8, 0.45],
	BACK: ["Walk", -2.2, 0.5],
	ROLL: ["Roll", 1.7, 0.75],
	RUN: ["Run", 1.5, 0.75],
	STAGGER: ["RecieveHit", 1.2, 0.6],
}
## Head turn at most (rad) while walking or standing.
const HEAD_MAX := 1.1


## Head turn for the display: [param turn] relative to the body (rad), limited.
static func head_turn(code: int, turn: float) -> float:
	if code == NONE or frightened(code):
		return 0.0
	return clampf(wrapf(turn, -PI, PI), -HEAD_MAX, HEAD_MAX)


## Whether someone with this reaction shows a frightened face ([CitizenFright]).
static func frightened(code: int) -> bool:
	return code == FLEE or code == STARTLE or code >= SCARED


## Code and head turn (rad) from the guest's reaction byte (flags >> 8).
static func from_byte(act: int) -> Vector2:
	var code := act & 31
	var turn := wrapf(float(act >> 5) * TAU / 8.0, -PI, PI)
	return Vector2(code, turn)
