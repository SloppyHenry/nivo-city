class_name StageNodes
extends RefCounted
## Which nodes of a model are coarser stages: `x_mitte` and `x_fern` only count while the model
## also holds their base `x`. A house that is merely called that way (`kranhaus_mitte`) is no stage.

const SUFFIXES: PackedStringArray = ["_fern", "_mitte"]
const META := &"is_stage"


## Whether [param node] ends with [param suffix] and, for stage suffixes, is a real stage.
static func matches(node: Node, root: Node, suffix: String) -> bool:
	if not node.name.ends_with(suffix):
		return false
	return not SUFFIXES.has(suffix) or is_stage(node, root)


## Remembered on the node: every mesh below a house asks for its parents.
static func is_stage(node: Node, root: Node) -> bool:
	if not node.has_meta(META):
		node.set_meta(META, _has_base(String(node.name), root))
	return node.get_meta(META)


static func _has_base(name: String, part: Node) -> bool:
	var root := part if part.owner == null else part.owner  # only a part of the model was asked for
	for suffix: String in SUFFIXES:
		if name.ends_with(suffix):
			var base := name.trim_suffix(suffix)
			var file := root.scene_file_path.get_file().get_basename()
			return base in [String(root.name), file] or root.find_child(base, true, false) != null
	return false
