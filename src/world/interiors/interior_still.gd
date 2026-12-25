class_name InteriorStill
extends RefCounted
## Parts of the airport buildings that are nodes of their own in the model and stand still in the
## game: gates of the halls, hangar doors, crane and the boarding bridges of the pier. From outside
## the near stage of the city shows them; inside they belong to the room and block like its walls.
## Gates of a bay ([StationCars]) move and are left out.

const DISTRICT := "Flughafen"
const PATTERN := "_(?:tor_\\w+|hangartor_\\w+|hallenkran|bruecke_\\d+)$"

static var _pattern := RegEx.create_from_string(PATTERN)


## These parts below [param root], none for other buildings.
static func nodes(root: Node, gates := PackedStringArray()) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if str(GlbMeta.extras(root).get("gebiet", "")) != DISTRICT:
		return out
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var name := String(node.name)
		if _pattern.search(name) == null:
			continue
		if not Array(gates).any(func(g: String) -> bool: return name.ends_with(g)):
			out.append(node as MeshInstance3D)
	return out


## Surfaces as [method InteriorMesh.surfaces], one list per part, at their place in the model
## [param key].
static func surfaces(root: Node3D, key: String, read: Dictionary) -> Array:
	var out := []
	for mi: MeshInstance3D in nodes(root, StationCars.gate_names(key)):
		var at := InteriorModel._local_pos(root, mi)
		var list := []
		for surf: Array in InteriorMesh.surfaces(mi.mesh, read):
			var arrays: Array = (surf[0] as Array).duplicate()
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, at) * points
			list.append([arrays, surf[1]])
		out.append(list)
	return out
