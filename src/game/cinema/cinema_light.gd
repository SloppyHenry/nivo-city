class_name CinemaLight
extends RefCounted
## House light of the hall the player sits in ([HallLights]): down while the film runs, a little
## up in a pause, bright without a film.

const PAUSED := 0.35

var _hall: int = 0
var _share: float = 1.0


## Moves towards the light for [param state] of [param hall]; [param on]: its film is on screen.
func update(tree: SceneTree, hall: String, state: Dictionary, on: bool, delta: float) -> void:
	var number := number_of(hall)
	HallLights.follow(tree, number, delta)
	if number != _hall:
		if _hall > 0:
			HallLights.dim(tree, _hall, 1.0)
		_hall = number
		_share = 1.0
	if _hall == 0:
		return
	var wanted := wanted_for(state) if on else 1.0
	if is_equal_approx(wanted, _share):
		return
	_share = move_toward(_share, wanted, delta / HallLights.FADE)
	HallLights.dim(tree, _hall, _share)


static func wanted_for(state: Dictionary) -> float:
	if (state.get("film", {}) as Dictionary).is_empty():
		return 1.0
	return 0.0 if bool(state.get("laeuft", false)) else PAUSED


## Number in a hall id like `saal_3_paerchen`; 0 for a place without house light (drive-in).
static func number_of(hall: String) -> int:
	return hall.get_slice("_", 1).to_int() if hall.begins_with("saal_") else 0
