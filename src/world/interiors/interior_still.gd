class_name InteriorStill
extends RefCounted
## Parts of the airport buildings that are nodes of their own in the model and stand still in the
## game: gates of the halls, hangar doors, crane and the boarding bridges of the pier. From outside
## the near stage of the city shows them; inside they belong to the room and block like its walls.
## The same goes for cranes, lid and machines of the power station.
## Gates of a bay ([StationCars]) and machines at work ([WorksMachines]) move and are left out.

## District (root extra `gebiet`) -> its parts.
const PATTERNS: Dictionary[String, String] = {
	"Flughafen": "_(?:tor_\\w+|hangartor_\\w+|hallenkran|bruecke_\\d+)$",
	"Kraftwerk":
	"^(?!.*_(?:aussen|innen|mitte|fern|schnee|blenden|tuer_\\w+|kabine_\\d+|lifttuer_\\w+|schranke_\\w+)$)",
}


## These parts below [param root], none for other buildings.
static func nodes(root: Node, gates := PackedStringArray()) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var words: String = PATTERNS.get(str(GlbMeta.extras(root).get("gebiet", "")), "")
	if words.is_empty():
		return out
	var pattern := RegEx.create_from_string(words)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var name := String(node.name)
		if pattern.search(name) == null:
			continue
		if not Array(gates).any(func(g: String) -> bool: return name.ends_with(g)):
			out.append(node as MeshInstance3D)
	return out


## Surfaces as [method InteriorMesh.surfaces], one list per part, at their place in the model
## [param key].
static func surfaces(root: Node3D, key: String, read: Dictionary) -> Array:
	var out := []
	var moving := StationCars.gate_names(key) + WorksMachines.part_names(key)
	for mi: MeshInstance3D in nodes(root, moving):
		out.append(_placed(root, mi, read))
	return out


## Surfaces of the doors to the roof that have no room to swing: they stand like the wall around
## them, else the top of the stairs lies open.
static func shut_doors(root: Node3D, read: Dictionary) -> Array:
	var out := []
	for node: Node in root.find_children(
		"*" + InteriorLeaves.ROOF_DOOR, "MeshInstance3D", true, false
	):
		var angle: Variant = GlbMeta.extras(node).get(InteriorLeaves.ANGLE)
		if angle != null and is_zero_approx(float(angle)):
			out.append_array(_placed(root, node as MeshInstance3D, read))
	return out


static func _placed(root: Node3D, mi: MeshInstance3D, read: Dictionary) -> Array:
	var at := InteriorModel._local_pos(root, mi)
	var list := []
	for surf: Array in InteriorMesh.surfaces(mi.mesh, read):
		var arrays: Array = (surf[0] as Array).duplicate()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, at) * points
		list.append([arrays, surf[1]])
	return list
