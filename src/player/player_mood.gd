class_name PlayerMood
extends RefCounted
## The own figure's situation for its idle gestures ([IdleGestures]): cold in snow, annoyed
## next to a locked car; and the stamp right away when E finds the car locked.

## From this much snow (falling or lying, 0..1) the figure feels cold.
const COLD_SNOW := 0.3


## Gives the figure of [param modes] its situation source.
static func wire(modes: PlayerModeSwitch) -> void:
	var av := modes.avatar
	if av == null or av.body == null:
		return
	av.body.motion.context = func() -> Dictionary:
		return {
			"kalt": WeatherView.snow_now >= COLD_SNOW,
			"abgeschlossen": modes.near_car() == PlayerModeSwitch.LOCKED_CAR,
		}


## E at a locked car: the figure stamps at once.
static func locked(modes: PlayerModeSwitch) -> void:
	var av := modes.avatar
	if av != null and av.body != null and modes.near_car() == PlayerModeSwitch.LOCKED_CAR:
		av.body.motion.gesture(IdleGestures.by_id("aufstampfen"))
