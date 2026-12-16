class_name PlayerModeRules
extends RefCounted
## Which mode a wish leads to (walk, car, bird view), without bird-view permission.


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
