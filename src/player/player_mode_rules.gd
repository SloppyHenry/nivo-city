class_name PlayerModeRules
extends RefCounted
## Which mode a wish leads to (on foot, car) and which car getting in takes.

## Kind of car in reach: AI traffic, the last borrowed car, the own car, a locked one.
enum Kind { NONE, AI, BORROWED, OWN, LOCKED }


## Target mode from the current mode and the wish; [param car_near] = car in reach.
static func target(
	current: PlayerModeSwitch.Mode, wish: PlayerModeSwitch.Wish, car_near: bool
) -> PlayerModeSwitch.Mode:
	if wish == PlayerModeSwitch.Wish.CAR:
		if current == PlayerModeSwitch.Mode.AUTO:
			return PlayerModeSwitch.Mode.FUSS
		if current == PlayerModeSwitch.Mode.FUSS and car_near:
			return PlayerModeSwitch.Mode.AUTO
	return current


## true for the numbers of [enum PlayerModeSwitch.Mode]; old saves may still carry 0.
static func is_mode(value: int) -> bool:
	return PlayerModeSwitch.Mode.values().has(value)


## Mode for the save file: whoever steers a boat starts on foot (in the water) again.
static func saved(mode: PlayerModeSwitch.Mode) -> int:
	return PlayerModeSwitch.Mode.FUSS if mode == PlayerModeSwitch.Mode.BOOT else mode


## Which car getting in takes: the nearest one that may be entered within [param radius];
## a locked one only counts when none of the others is in reach. Distances in m, INF = none.
static func pick(ai: float, borrowed: float, own: float, locked: float, radius: float) -> Kind:
	var best := Kind.NONE
	var best_dist := radius
	for entry: Array in [[Kind.OWN, own], [Kind.BORROWED, borrowed], [Kind.AI, ai]]:
		var d: float = entry[1]
		if d < best_dist or (best == Kind.NONE and d <= best_dist):
			best = entry[0]
			best_dist = d
	if best == Kind.NONE and locked <= radius:
		return Kind.LOCKED
	return best
