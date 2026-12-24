class_name InteriorLeaves
extends RefCounted
## Inner door leaves of an authored building: stairwell doors (`_tuer_treppe_e<n>`), the
## doors along the hallways (`_tuer_e<n>_vorn0`, `_tuer_e<n>_hinten_l0`) and those between
## the rooms of public buildings (`_tuer_e<n>_saal`, `_schalter`, …). They are nodes of
## their own in the model; [InteriorRoom] hangs those of its floor as [InteriorLeaf], the
## city's near stage leaves them out.

const PATTERN := (
	"_tuer_(?:treppe_e(\\d+)|e(\\d+)_(?:vorn\\d+|hinten_[lr]\\d+|haupt|saal|schalter|sortierung"
	+ "|gericht|wache|halle|ambulanz|notaufnahme))$"
)
## Elevator parts ([InteriorLift] shows them); the near stage leaves them out as well.
const LIFT_PATTERN := "_(?:lifttuer_e\\d+_\\d+_[lr]|kabine_\\d+|liftanzeige_\\d+|liftruf_\\d+)$"
## Doors of the cinema: between its rooms and of the toilets; its exits and the lift stay shut.
const CINEMA_PATTERN := "_kino_(?:tuer_\\w+|kabine_\\d+_\\d+)$"
const SHUT_PATTERN := "_kino_(?:notausgang_\\w+|aufzugtuer_\\w+|aufzug)$"
const NODE_NAME := "Tueren"
const DEFAULT_ANGLE := 90.0

static var _pattern := RegEx.create_from_string(PATTERN)
static var _lift_pattern := RegEx.create_from_string(LIFT_PATTERN)
static var _cinema := RegEx.create_from_string(CINEMA_PATTERN)
static var _shut := RegEx.create_from_string(SHUT_PATTERN)


## All inner leaves below [param root]:
## {name, etage, treppe, pos (hinge), mitte (from the hinge), winkel, mesh}.
static func read(root: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var hit := _pattern.search(node.name)
		var mi := node as MeshInstance3D
		if mi.mesh != null and hit == null:
			_read_cinema(root, mi, out)
		if hit == null or mi.mesh == null:
			continue
		var stairs := not hit.get_string(1).is_empty()
		var center := mi.mesh.get_aabb().get_center()
		var angle := float(GlbMeta.extras(mi).get("oeffnen_grad", DEFAULT_ANGLE))
		(
			out
			. append(
				{
					"name": String(mi.name),
					"etage": int(hit.get_string(1) if stairs else hit.get_string(2)),
					"treppe": stairs,
					"pos": InteriorModel._local_pos(root, mi),
					"mitte": Vector3(center.x, 0.0, center.z),
					"winkel": deg_to_rad(angle),
					"mesh": mi.mesh,
					"schild": DoorModels.plate_of(mi),
				}
			)
		)
	return out


## Adds [param mi] if it is a leaf of the cinema; `zu`: never opens.
static func _read_cinema(root: Node3D, mi: MeshInstance3D, out: Array[Dictionary]) -> void:
	var shut := _shut.search(mi.name) != null
	if not shut and _cinema.search(mi.name) == null:
		return
	var center := mi.mesh.get_aabb().get_center()
	var leaf := {"name": String(mi.name), "etage": 0, "treppe": false, "mesh": mi.mesh}
	leaf["pos"] = InteriorModel._local_pos(root, mi)
	leaf["mitte"] = Vector3(center.x, 0.0, center.z)
	leaf["winkel"] = deg_to_rad(float(GlbMeta.extras(mi).get("oeffnen_grad", DEFAULT_ANGLE)))
	leaf["zu"] = shut
	out.append(leaf)


## Names of the inner leaves and elevator parts below [param root] (kept out of the near stage).
static func names(root: Node3D) -> PackedStringArray:
	var out := PackedStringArray()
	for d: Dictionary in read(root):
		if not d.get("zu", false):  # exits belong to the facade as well
			out.append(d["name"])
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if _lift_pattern.search(node.name) != null:
			out.append(String(node.name))
	return out


## The leaf of unit [param unit] on floor [param floor_index]: the model names it after the
## unit (`_tuer_e3_vorn1`); {} if it has none.
static func of_unit(m: InteriorModel, floor_index: int, unit: String) -> Dictionary:
	var ending := "_tuer_e%d_%s" % [floor_index, unit]
	for leaf: Dictionary in m.leaves:
		if str(leaf["name"]).ends_with(ending):
			return leaf
	return {}


## Hangs the leaves of floor [param floor_index] (a whole house: all) below [param parent].
static func hang(m: InteriorModel, floor_index: int, parent: Node3D) -> void:
	if m.leaves.is_empty():
		return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	var units := {}
	for d: Dictionary in FlatDoors.of(m, floor_index):
		if d.has("blatt"):
			units[d["blatt"]] = d
	for data: Dictionary in m.leaves:
		if m.floors > 1 and int(data["etage"]) != floor_index:
			continue
		var leaf := InteriorLeaf.new()
		leaf.name = str(data["name"])
		leaf.build(data)
		if units.has(data["name"]):
			var unit: Dictionary = units[data["name"]]
			var label := "%d.%d" % [floor_index, int(unit["nr"])]
			leaf.name = FlatDoors.node_name(label)
			leaf.lock(label, unit["rein"], NeonPalette.NEON_CYAN)
		holder.add_child(leaf)
	parent.add_child(holder)


## The hung leaf of apartment [param nr] on the current floor of [param r]: from the model,
## else the one of a generated building ([InteriorFlats]); null if it has none.
static func unit_leaf(r: InteriorRoom, nr: int) -> Node3D:
	if r == null or r.floor_node() == null:
		return null
	var node := FlatDoors.node_name("%d.%d" % [r.current_floor, nr])
	var leaf := r.floor_node().get_node_or_null(NODE_NAME + "/" + node) as Node3D
	if leaf == null:
		leaf = r.get_node_or_null("Wohnungstueren%d/%s" % [r.current_floor, node]) as Node3D
	return leaf
