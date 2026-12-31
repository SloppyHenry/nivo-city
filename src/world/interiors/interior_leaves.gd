class_name InteriorLeaves
extends RefCounted
## Inner door leaves of an authored building: stairwell doors (`_tuer_treppe_e<n>`), the
## doors along the hallways (`_tuer_e<n>_vorn0`, `_tuer_e<n>_hinten_l0`) and those between
## the rooms of public buildings (`_tuer_e<n>_saal`, `_schalter`, …). Newer models name them
## after any room; there every `_tuer_…` with `oeffnen_grad` that is no entrance counts, as long as
## the model lists its entrances: without them an outer portal looks the same.
## They are nodes of their own in the model; [InteriorRoom] hangs those of its floor as
## [InteriorLeaf], the city's near stage leaves them out.

const PATTERN := (
	"_tuer_(?:treppe_e(\\d+)|e(\\d+)_(?:vorn\\d+|hinten_[lr]\\d+|haupt|saal|schalter|sortierung"
	+ "|gericht|wache|halle|ambulanz|notaufnahme))$"
)
## Names of leaves that also need [constant ANGLE] (glazed balcony doors have none).
const ANY_PATTERN := "(?<!_griff)_tuer_(?:treppe_e(\\d+)|e(\\d+)|(dach$))?"
const ANGLE := "oeffnen_grad"
const ROOF_DOOR := "_tuer_dach"
## Elevator parts ([InteriorLift] shows them); the near stage leaves them out as well.
const LIFT_PATTERN := "_(?:lifttuer_e\\d+_\\d+(?:_[lr])?|kabine_\\d+|liftanzeige_\\d+|liftruf_\\d+)$"
## Doors of the cinema: between its rooms and of the toilets; its exits and the lift stay shut.
const CINEMA_PATTERN := "_kino_(?:tuer_\\w+|kabine_\\d+_\\d+)$"
const SHUT_PATTERN := "_kino_(?:notausgang_\\w+|aufzugtuer_\\w+|aufzug)$"
## A leaf this close (m) to the facade of an entrance and parallel to it is an outer door.
const FACADE := 0.6
## The hinge sits at most this far (m) from an edge of the leaf.
const HINGE := 0.3
## A leaf named after a room is the door of its unit this close (m) to the wall of the hallway.
const AT_DOOR := 1.0
const NODE_NAME := "Tueren"
const DEFAULT_ANGLE := 90.0

static var _pattern := RegEx.create_from_string(PATTERN)
static var _any_pattern := RegEx.create_from_string(ANY_PATTERN)
static var _lift_pattern := RegEx.create_from_string(LIFT_PATTERN)
static var _cinema := RegEx.create_from_string(CINEMA_PATTERN)
static var _shut := RegEx.create_from_string(SHUT_PATTERN)


## All inner leaves below [param root]:
## {name, etage, treppe, pos (hinge), mitte (from the hinge), winkel, mesh}.
static func read(root: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var entrances := BuildingEntrances.read(root)
	var outer := BuildingEntrances.door_suffixes(entrances)
	outer.append_array(BuildingAssets.LEAVES)
	var extras := GlbMeta.extras(root)
	var house := extras.has("etagen") or extras.has("raeume")  # no vehicle
	var by_angle := house and not entrances.is_empty()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and _read_cinema(root, mi, out):
			continue
		var hit := _hit(mi, outer) if by_angle else _pattern.search(mi.name)
		if hit == null or mi.mesh == null:
			continue
		var angle := float(GlbMeta.extras(mi).get(ANGLE, DEFAULT_ANGLE))
		if is_zero_approx(angle):  # no room to swing: stays shut and blocks like a wall
			continue
		if _pattern.search(mi.name) == null:
			if _on_facade(root, mi, entrances) or not _hinged(mi.mesh.get_aabb()):
				continue
		var stairs := not hit.get_string(1).is_empty()
		var center := mi.mesh.get_aabb().get_center()
		(
			out
			. append(
				{
					"name": String(mi.name),
					"etage": _floor(root, mi, hit),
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
static func _read_cinema(root: Node3D, mi: MeshInstance3D, out: Array[Dictionary]) -> bool:
	var shut := _shut.search(mi.name) != null
	if not shut and _cinema.search(mi.name) == null:
		return false
	var center := mi.mesh.get_aabb().get_center()
	var leaf := {"name": String(mi.name), "etage": 0, "treppe": false, "mesh": mi.mesh}
	leaf["pos"] = InteriorModel._local_pos(root, mi)
	leaf["mitte"] = Vector3(center.x, 0.0, center.z)
	leaf["winkel"] = deg_to_rad(float(GlbMeta.extras(mi).get(ANGLE, DEFAULT_ANGLE)))
	leaf["zu"] = shut
	out.append(leaf)
	return true


## Match of an inner leaf, null for other parts and for the leaves in [param outer].
static func _hit(mi: MeshInstance3D, outer: PackedStringArray) -> RegExMatch:
	var hit := _pattern.search(mi.name)
	if hit != null or not GlbMeta.extras(mi).has(ANGLE):
		return hit
	for suffix: String in outer:
		if mi.name.ends_with(suffix):
			return null
	return _any_pattern.search(mi.name)


## Whether the leaf hangs in the facade of one of [param entrances], on any floor.
static func _on_facade(root: Node3D, mi: MeshInstance3D, entrances: Array[Dictionary]) -> bool:
	var box := mi.mesh.get_aabb()
	var center := InteriorModel._local_pos(root, mi) + box.get_center()
	var along_x := box.size.x >= box.size.z
	for e: Dictionary in entrances:
		var dir: Vector2 = e["dir"]
		var pos: Vector3 = e["pos"]
		if along_x and absf(dir.y) > 0.5 and absf(center.z - pos.z) < FACADE:
			return true
		if not along_x and absf(dir.x) > 0.5 and absf(center.x - pos.x) < FACADE:
			return true
	return false


## Whether the leaf turns on one of its edges; a wall panel turning on its middle is no door.
static func _hinged(box: AABB) -> bool:
	var axis := 0 if box.size.x >= box.size.z else 2
	return minf(absf(box.position[axis]), absf(box.end[axis])) < HINGE


## Floor index from the name; the roof door belongs to the top floor, others go by height.
static func _floor(root: Node3D, mi: MeshInstance3D, hit: RegExMatch) -> int:
	var named := hit.get_string(1) + hit.get_string(2)
	if not named.is_empty():
		return int(named)
	var extras := GlbMeta.extras(root)
	var top := maxi(int(extras.get("etagen", 1)) - 1, 0)
	var height := float(extras.get("etagenhoehe_m", 0.0))
	if top == 0 or height <= 0.0:
		return 0
	var y := InteriorModel._local_pos(root, mi).y
	return clampi(int(floorf((y + 0.5) / height)), 0, top)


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
## unit (`_tuer_e3_vorn1`) or after the unit's first room (`_tuer_e3_vorn1_wohnen`), then the one
## within [constant AT_DOOR] of [param at] counts; {} if it has none.
static func of_unit(
	m: InteriorModel, floor_index: int, unit: String, at: Vector3 = Vector3.INF
) -> Dictionary:
	var ending := "_tuer_e%d_%s" % [floor_index, unit]
	var best := {}
	var best_d := AT_DOOR
	for leaf: Dictionary in m.leaves:
		var leaf_name := str(leaf["name"])
		if leaf_name.ends_with(ending):
			return leaf
		if not at.is_finite() or not leaf_name.contains(ending + "_"):
			continue
		var c: Vector3 = leaf["pos"] + leaf["mitte"]
		var d := Vector2(c.x - at.x, c.z - at.z).length()
		if d < best_d:
			best_d = d
			best = leaf
	return best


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
