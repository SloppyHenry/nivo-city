class_name HomeCeiling
extends RefCounted
## Pieces hung from the ceiling at home (mounting "decke"). The state's `y` is the fixing
## point on the underside of the ceiling; the rules set it (`einrichtung_decke.rs`,
## [method HomeRules.ceiling_y]). New models hang down from their origin, older lamps have it
## at their lower end ("oberkante" in the catalog says how far they reach above it).

const MOUNTING := "decke"
## Anything usable on the floor comes before a lamp overhead that is this much nearer (m).
const LATER := 0.5

## Catalog piece -> how far the model reaches above its origin.
static var _tops: Dictionary = {}


static func hangs(def: Dictionary) -> bool:
	return str(def.get("montage", "boden")) == MOUNTING


## Does catalog piece [param teil] hang from the ceiling?
static func is_hung(teil: String) -> bool:
	return _table().has(teil)


## Where the node of piece [param teil] goes when its state says [param at].
static func node_pos(teil: String, at: Vector3) -> Vector3:
	return at - Vector3(0.0, float(_table().get(teil, 0.0)), 0.0)


## Spot on the floor below [param at] for a hung piece, else [param at] itself.
static func foot(def: Dictionary, at: Vector3) -> Vector3:
	return Vector3(at.x, HomeEditorSnap.FLOOR_Y, at.z) if hangs(def) else at


## How far the node of a placed piece hangs above the floor (0 for all others).
static func drop(node: Node3D) -> float:
	var piece: Dictionary = node.get_meta("piece", {})
	if not is_hung(str(piece.get("teil", ""))):
		return 0.0
	return node.position.y - HomeEditorSnap.FLOOR_Y


## Lower end of piece [param p] (state entry).
static func low_end(def: Dictionary, p: Dictionary) -> float:
	var y := float(p.get("y", 0.0))
	return y - float(def.get("hoehe", 0.5)) if hangs(def) else y


## Spot at the ceiling above floor spot [param at] of [method HomeEditorLocate.floor_at], with
## a plumb line that shows what lies below.
static func lift(at: Dictionary, ceiling_y: float) -> Dictionary:
	var low: Vector3 = at["pos"]
	var high := Vector3(low.x, ceiling_y, low.z)
	at["pos"] = high
	(at["guides"] as Array).append([low, high])
	return at


static func _table() -> Dictionary:
	if _tops.is_empty():
		for d: Dictionary in HomeRules.catalog().get("moebel", []):
			if hangs(d):
				_tops[str(d["id"])] = float(d.get("oberkante", 0.0))
	return _tops
