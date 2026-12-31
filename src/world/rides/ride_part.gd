class_name RidePart
extends RefCounted
## One moving part of a ride as its model describes it (`beweglich` in `fahrgeschaeft_json`):
## a door, a lever or a button that turns or slides between two ends.

var node: Node3D
var _rest := Transform3D()
var _axis := Vector3.UP
var _way := Vector2.ZERO
var _turns := true
var _share := NAN


## The part [param raw] shown by [param p_node], which rests where the model has it.
static func of(p_node: Node3D, raw: Dictionary) -> RidePart:
	var out := RidePart.new()
	out.node = p_node
	out._rest = p_node.transform
	out._turns = str(raw["art"]) == "drehen"
	match str(raw["achse"]):
		"x":
			out._axis = Vector3.RIGHT
		"y":
			out._axis = Vector3.FORWARD
	if raw["weg"] is Array:
		out._way = Vector2(raw["weg"][0], raw["weg"][1])
	return out


## Puts the part at [param share] of its way (0–1).
func put(share: float) -> void:
	if share == _share:
		return
	_share = share
	turn(lerpf(_way.x, _way.y, share))


## Turns the part by [param amount] degrees, or slides it by that many metres.
func turn(amount: float) -> void:
	if _turns:
		var basis := _rest.basis * Basis(_axis, deg_to_rad(amount))
		node.transform = Transform3D(basis, _rest.origin)
	else:
		node.transform = _rest.translated(_axis * amount)
