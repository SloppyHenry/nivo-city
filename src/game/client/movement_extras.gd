class_name MovementExtras
extends RefCounted
## Optional fields of a movement report: place, announced jump to another spot, and for a server
## that takes them swimming (posture and height of the feet, [member ClientState.swim_net]) and
## the number of the last jump on foot ([member ClientState.jump_net]).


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
	if state.jump_net and swim.has(JumpRules.FLAG):
		msg[JumpRules.FLAG] = int(swim[JumpRules.FLAG])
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
	var out := {"haltung": p, JumpRules.FLAG: avatar.jump.count}
	var high := (
		SwimRules.on_deck(at.y, Vector2(at.x, at.z)) or RideGround.has(avatar.global_position)
	)
	if p != AvatarSwim.Posture.DRY or high:
		out["hoehe"] = at.y
	return out
