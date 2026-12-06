class_name GlbMeta
extends RefCounted
## Reads the Blender metadata (glTF extras) from GLB instances.
##
## In Godot 4.7 the extras end up as the meta key `extras` (dictionary) on
## every node that carries them — the import root itself has none, they are
## one level below (glTF root node). [method extras] therefore collects the
## node's direct meta keys, its `extras` and — when called on the
## import root — also one level below (first hit wins).
## Pure: creates no nodes, only reads.


## All metadata of the node: direct meta keys plus `extras`; on the
## import root also the level below (without overwriting).
static func extras(node: Node) -> Dictionary:
	var out := {}
	_collect(node, out, true)
	return out


## A meta field as parsed JSON (dictionary/array); null on error.
static func json_extra(node: Node, key: StringName) -> Variant:
	var raw: Variant = extras(node).get(key, "")
	if typeof(raw) != TYPE_STRING:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed != null else null


## The GLB's LOD table: {"nah": …, "fern": …, "fern_ab_m": …,
## "voxel_fern_m": …}; empty if the GLB has none.
static func lod(root: Node) -> Dictionary:
	var raw: Variant = extras(root).get(&"lod_json", "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw as Dictionary if raw is Dictionary else {}
	var parsed: Variant = JSON.parse_string(raw as String)
	return parsed as Dictionary if parsed is Dictionary else {}


## Blender coordinates [x, y, z] to Godot: Vector3(x, z, -y).
static func to_godot(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[2]), -float(v[1]))


## The first descendant whose name ends with [suffix]; null if none.
static func find_part(root: Node, suffix: String) -> Node3D:
	for child: Node in root.find_children("*", "", true, false):
		if child.name.ends_with(suffix) and child is Node3D:
			return child as Node3D
	return null


## Collects the node's direct metas and `extras`; at the root one level deeper.
static func _collect(node: Node, out: Dictionary, is_root: bool) -> void:
	for key: StringName in node.get_meta_list():
		if key == &"extras":
			var e: Variant = node.get_meta(&"extras")
			if typeof(e) == TYPE_DICTIONARY:
				for k: Variant in e:
					if not out.has(k):
						out[k] = e[k]
		elif not out.has(key):
			out[key] = node.get_meta(key)
	if is_root:
		for child: Node in node.get_children():
			_collect(child, out, false)
