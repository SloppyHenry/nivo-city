class_name HomePieceModel
extends RefCounted
## Where the model of a catalog piece lies and how it stands on its spot. The state names the
## middle of the footprint at the lower end (hung pieces: at the ceiling). Models made for
## other buildings may have their origin elsewhere, say at the wall behind them; the catalog
## then tells where that spot is in the model ("versatz"), and the model is shifted by it.

const DIR := "res://assets/models/innen/%s/%s.glb"

static var _defs: Dictionary = {}


static func path(teil: String) -> String:
	return DIR % [str(_def(teil).get("ordner", "wohnungsmoebel")), teil]


## [param node] itself, or a holder with it when the model has its origin elsewhere.
static func centred(node: Node3D, teil: String) -> Node3D:
	var at := offset(teil)
	if at == Vector3.ZERO:
		return node
	var holder := Node3D.new()
	holder.name = "Halter"
	node.position -= at
	holder.add_child(node)
	return holder


## Spot of piece [param teil] in the space of its model.
static func offset(teil: String) -> Vector3:
	var raw: Array = _def(teil).get("versatz", [])
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2])) if raw.size() == 3 else Vector3.ZERO


static func _def(teil: String) -> Dictionary:
	if _defs.is_empty():
		for d: Dictionary in HomeRules.catalog().get("moebel", []):
			_defs[str(d["id"])] = d
	return _defs.get(teil, {})
