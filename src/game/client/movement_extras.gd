class_name MovementExtras
extends RefCounted
## Optional fields of a movement report: place, announced jump, and swimming (posture and
## height of the feet) for a server that takes them ([member ClientState.swim_net]).


## [param msg] with the extras of [param report] ([MovementThrottle]).
static func add(
	msg: Dictionary, report: Dictionary, place: Dictionary, state: ClientState
) -> Dictionary:
	if not place.is_empty():
		msg["ort"] = place
	if report.get("jump", false):
		msg["sprung"] = 1
	var swim: Dictionary = report.get("swim", {})
	if state.swim_net and not swim.is_empty():
		msg["haltung"] = int(swim["haltung"])
		if swim.has("hoehe"):
			msg["hoehe"] = snappedf(float(swim["hoehe"]), 0.01)
	return msg


## Swim fields of the own figure [param avatar]; in the car [param car] (null = none) its height,
## which tells the level of a car park.
static func of(avatar: AvatarController, car: PlayerCar = null) -> Dictionary:
	if car != null:
		return {"haltung": AvatarSwim.Posture.DRY, "hoehe": car.position.y}
	if avatar == null:
		return {}
	var p := int(avatar.swim.posture)
	var at := avatar.position
	var high := (
		SwimRules.on_deck(at.y, Vector2(at.x, at.z)) or RideGround.has(avatar.global_position)
	)
	if p == AvatarSwim.Posture.DRY and not high:
		return {"haltung": p}
	return {"haltung": p, "hoehe": avatar.position.y}
