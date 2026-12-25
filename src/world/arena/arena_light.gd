class_name ArenaLight
extends Node3D
## The plain light of an [ArenaHall] that lets everybody see the way and each other: a few wide,
## soft lamps without shadows in hall, foyer and over the entrance, small ones in dressing rooms
## and on stairs. The hall's part ([member level]) is up while people come and go and goes down for
## the bands; the light show may set it as well.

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
## Over the barriers outside, where people queue; seen from the whole forecourt.
const ENTRANCE: Array[Vector3] = [Vector3(-8.0, 5.0, -79.0), Vector3(8.0, 5.0, -79.0)]
const ENTRANCE_REACH := 15.0
const ENTRANCE_ENERGY := 1.6
const ENTRANCE_NEAR_M := 60.0
const HALL_REACH := 32.0
const FOYER_REACH := 20.0
const HALL_ENERGY := 5.0
const FOYER_ENERGY := 3.0
## Dressing rooms and showers on both floors and both sides (x is mirrored): their ceiling lamps
## hang too high to light the floor.
const ROOMS: Array[Vector3] = [
	Vector3(19.25, 3.4, 46.4),
	Vector3(23.75, 3.4, 46.4),
	Vector3(28.25, 3.4, 46.4),
	Vector3(19.25, 8.4, 46.4),
	Vector3(23.75, 8.4, 46.4),
	Vector3(28.25, 8.4, 46.4),
]
const ROOM_REACH := 6.5
const ROOM_ENERGY := 0.7
## Stairs between the floors, on both sides as well.
const STAIRS: Array[Vector3] = [Vector3(43.0, 5.4, 25.2), Vector3(43.0, 11.0, 25.2)]
const STAIRS_REACH := 9.0
const STAIRS_ENERGY := 0.9
## Lamps of rooms and stairs go out from here on (m).
const NEAR_M := 25.0
const NEAR_FADE_M := 8.0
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
var rooms: Array[OmniLight3D] = []
var stairs: Array[OmniLight3D] = []
var _now := 1.0


func _init() -> void:
	name = "Grundlicht"
	for at: Vector3 in HALL:
		hall.append(_lamp(at, HALL_REACH, HALL_ENERGY))
	for at: Vector3 in FOYER:
		foyer.append(_lamp(at, FOYER_REACH, FOYER_ENERGY))
	for at: Vector3 in ENTRANCE:
		var lamp := _near(_lamp(at, ENTRANCE_REACH, ENTRANCE_ENERGY))
		lamp.distance_fade_begin = ENTRANCE_NEAR_M
	for side: Vector3 in [Vector3.ONE, Vector3(-1.0, 1.0, 1.0)]:
		for at: Vector3 in ROOMS:
			rooms.append(_near(_lamp(at * side, ROOM_REACH, ROOM_ENERGY)))
		for at: Vector3 in STAIRS:
			stairs.append(_near(_lamp(at * side, STAIRS_REACH, STAIRS_ENERGY)))


func _process(delta: float) -> void:
	if _now != level:
		_set_hall(move_toward(_now, level, delta / FADE_S))


## Lamps by the section of the model they belong to.
func by_section() -> Dictionary[String, Array]:
	return {"saal": hall, "foyer": foyer, "backstage": rooms, "umgang": stairs}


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


static func _near(lamp: OmniLight3D) -> OmniLight3D:
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = NEAR_M
	lamp.distance_fade_length = NEAR_FADE_M
	return lamp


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
