class_name ArenaLight
extends Node3D
## The plain light of an [ArenaHall] that lets everybody see the way and each other: a few wide,
## soft lamps without shadows in hall and foyer. The hall's part ([member level]) is up while
## people come and go and goes down for the bands; the light show may set it as well.

## Lamps in the hall's space.
const HALL: Array[Vector3] = [
	Vector3(-21, 13, -21),
	Vector3(21, 13, -21),
	Vector3(-22, 13, 7),
	Vector3(22, 13, 7),
	Vector3(0, 14, -6),
]
const FOYER: Array[Vector3] = [
	Vector3(-30, 5.5, -56), Vector3(-10, 5.5, -58), Vector3(10, 5.5, -58), Vector3(30, 5.5, -56)
]
const HALL_REACH := 32.0
const FOYER_REACH := 20.0
const HALL_ENERGY := 5.0
const FOYER_ENERGY := 3.0
## Below 1 the light falls off slowly: even, without bright spots under the lamps.
const FALL_OFF := 0.5
## Level of the hall while a band plays, and how long the way there takes (s).
const SHOW_LEVEL := 0.4
const FADE_S := 5.0
## Energy of the audience ([code]ArenaNative.moment[/code]) from which on a band plays.
const PLAYING := 0.3

## Wanted level of the hall, 0 to 1 (full light while people come and go); always faded.
var level := 1.0
## Set by a light show that leads [member level] itself: [method follow] then leaves it alone.
var guided := false
var hall: Array[OmniLight3D] = []
var foyer: Array[OmniLight3D] = []
var _now := 1.0


func _init() -> void:
	name = "Grundlicht"
	for at: Vector3 in HALL:
		hall.append(_lamp(at, HALL_REACH, HALL_ENERGY))
	for at: Vector3 in FOYER:
		foyer.append(_lamp(at, FOYER_REACH, FOYER_ENERGY))


func _process(delta: float) -> void:
	if _now != level:
		_set_hall(move_toward(_now, level, delta / FADE_S))


## Level for an audience that moves this much; [param at_once] without fading.
func follow(energy: float, at_once := false) -> void:
	if guided:
		return
	level = SHOW_LEVEL if energy >= PLAYING else 1.0
	if at_once:
		_set_hall(level)


func _set_hall(to: float) -> void:
	_now = to
	for lamp: OmniLight3D in hall:
		lamp.light_energy = HALL_ENERGY * to


func _lamp(at: Vector3, reach: float, energy: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.omni_attenuation = FALL_OFF
	lamp.light_energy = energy
	lamp.light_color = NeonPalette.LAMP_SOFT
	lamp.light_specular = 0.2
	add_child(lamp)
	return lamp
