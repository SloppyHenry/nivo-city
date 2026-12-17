class_name PlayerModeRules
extends RefCounted
## Which mode a wish leads to (on foot, car).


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
