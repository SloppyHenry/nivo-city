class_name ArenaPlaces
extends RefCounted
## The places to sit in the arenas of the map, for server and players alike ([HouseSeats]).
## Whoever of the audience sits where a player wants to sit makes room.


## Takes the arenas of the map into [param venues].
static func add_to(venues: NightVenues) -> void:
	if not ClassDB.class_exists(NightVenues.NATIVE):
		return
	for xf: Transform3D in Arena.spots(func(_x: float, _z: float) -> float: return 0.0):
		venues.add(Arena.MODEL, xf)


## Tells every hall of [param halls] which seats players have.
static func wire(life: NightLife, halls: Array[ArenaHall]) -> void:
	for hall: ArenaHall in halls:
		hall.taken = taken_in.bind(life, hall)


## The cushions players sit on, in the space of [param hall].
static func taken_in(life: NightLife, hall: ArenaHall) -> PackedVector3Array:
	var out := PackedVector3Array()
	var house := life.venues.venue(InteriorGame.site_id(Arena.MODEL, hall.transform))
	if house != null:
		for i: int in life.taken_in(house):
			if i < house.stands.size():
				out.append(house.stands[i]["polster"])
	return out
