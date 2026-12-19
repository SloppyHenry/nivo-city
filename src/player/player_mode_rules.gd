class_name PlayerModeRules
extends RefCounted
## Which mode a wish leads to (walk, car, bird view), without bird-view permission, and which
## car getting in takes.

## Kind of car in reach: AI traffic, the last borrowed car, the own car, a locked one.
enum Kind { NONE, AI, BORROWED, OWN, LOCKED }


## Target mode from the current mode and the wish; [param car_near] = car in reach.
static func target(
	current: PlayerModeSwitch.Mode, wish: PlayerModeSwitch.Wish, car_near: bool
) -> PlayerModeSwitch.Mode:
	match wish:
		PlayerModeSwitch.Wish.WALK:
			return (
				PlayerModeSwitch.Mode.FUSS
				if current == PlayerModeSwitch.Mode.VOGEL
				else PlayerModeSwitch.Mode.VOGEL
			)
		PlayerModeSwitch.Wish.BIRD:
			return PlayerModeSwitch.Mode.VOGEL
		PlayerModeSwitch.Wish.CAR:
			if current == PlayerModeSwitch.Mode.AUTO:
				return PlayerModeSwitch.Mode.FUSS
			if current == PlayerModeSwitch.Mode.FUSS and car_near:
				return PlayerModeSwitch.Mode.AUTO
			if current == PlayerModeSwitch.Mode.VOGEL:
				return PlayerModeSwitch.Mode.AUTO
	return current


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
