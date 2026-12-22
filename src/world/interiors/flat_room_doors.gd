class_name FlatRoomDoors
extends RefCounted
## Room and bath doors of a bought apartment or house: every inner opening of the plan
## ([InteriorFlatModel]) gets a frame, those of door width also a leaf from the furniture
## catalog that opens for anybody near it ([InteriorLeaf]) and never blocks.

const NODE_NAME := "Zimmertueren"
## Opening widths that take a door leaf (m); wider and narrower ones only get a frame.
const LEAF_MIN := 0.9
const LEAF_MAX := 1.5
## Height of all openings (`interior/masse.rs`, `tuer_h`).
const HEIGHT := 2.45
## Leaf by building style (`wohnung::Stil`: Kammer, Platte, Altbau, Haus, Glas).
const DOORS: Array[String] = [
	"tuer_schrott",
	"tuer_weiss_2feld",
	"tuer_weiss_kassette",
	"tuer_holz_kassette",
	"tuer_holz_glas"
]
## The walls between rooms (`grundriss::P`) are thinner than the frame of these models.
const MODEL_WIDTH := 1.0


## Hangs the doors of [param r] below it (nothing for other models).
static func hang(r: InteriorRoom) -> void:
	var m := r.model as InteriorFlatModel
	if m == null or r.has_node(NODE_NAME):
		return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	for o: Dictionary in m.plan.get("openings", []):
		var width := float(o["breite"])
		var node: Node3D
		if width < LEAF_MIN or width > LEAF_MAX:
			node = DoorModels.frame(width, HEIGHT, float(o["wand"]))
		else:
			node = _door(DOORS[clampi(int(m.plan.get("stil", 1)), 0, DOORS.size() - 1)], width)
			# The leaf swings towards the model's -z: away from the hallway, into the room.
			node.rotation.y = PI if _hall_side(m, o["pos"]) < 0.0 else 0.0
		node.position = o["pos"]
		holder.add_child(node)
	r.add_child(holder)


## Side (z) of the opening at [param at] that belongs to the hallway, landing or living room.
static func _hall_side(m: InteriorFlatModel, at: Vector3) -> float:
	var ahead := m.room_name(at + Vector3(0, 0.5, 0.6))
	return -1.0 if ahead in ["Schlafen", "Arbeiten", "Bad", "Küche", "Kinderzimmer"] else 1.0


static func _door(id: String, width: float) -> Node3D:
	var node := HomeFurnishing.instantiate_piece(id)
	InteriorLook.tune_node(node)
	var stretch := Vector3(width / MODEL_WIDTH, HEIGHT / HomeFurnishing.DOOR_MODEL_HEIGHT, 1.0)
	var root := Node3D.new()
	var old := DoorModels.part(node, "_tuer")
	var data := {
		"name": String(old.name),
		"pos": old.position * stretch,
		"mitte": Vector3(old.mesh.get_aabb().get_center().x * stretch.x, 0, 0),
		"winkel": deg_to_rad(float(GlbMeta.extras(old).get("oeffnen_grad", 95.0))),
		"mesh": old.mesh,
		"streckung": stretch,
	}
	old.get_parent().remove_child(old)
	old.free()
	node.scale = stretch
	root.add_child(node)
	var leaf := InteriorLeaf.new()
	leaf.name = "Blatt"
	leaf.build(data)
	root.add_child(leaf)
	return root
