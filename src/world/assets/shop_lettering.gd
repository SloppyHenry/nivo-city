class_name ShopLettering
extends RefCounted
## Lettering that a shop's model brings along. The signs of a shop come from its business
## ([ShopSigns]), so the model's own letters go; their place shows where the sign belongs.

## Part of the node name of every lettering mesh, in all stages and languages.
const PART := "_schrift"
## Lettering inside the house stays.
const INSIDE: PackedStringArray = ["_innen", "_moebel", "_ug"]
## Shops whose lettering is no sign: the price mast of the petrol station.
const KEPT: PackedStringArray = ["stadtbauten/tankstelle"]
## Letters above this much of the lowest line (m) belong to a second, higher sign.
const LINE_M := 1.6


## Whether the letters of model [param key] go.
static func goes(key: String) -> bool:
	return HouseKind.is_shop(key) and not KEPT.has(key)


## Takes the lettering out of [param root] and returns the boxes it had in the near stage:
## the place for the sign, and everything together (no volume = none).
static func take(root: Node3D, key: String, lang: String) -> Array[AABB]:
	var out: Array[AABB] = [AABB(), AABB()]
	if not goes(key):
		return out
	var wanted := AssetLanguage.resolve(root, lang)
	var gone: Array[Node] = []
	for mi: MeshInstance3D in root.find_children("*" + PART + "*", "MeshInstance3D", true, false):
		if GlbFlattener._skipped(mi, root, INSIDE):
			continue
		gone.append(mi)
		if GlbFlattener._skipped(mi, root, BuildingAssets.SKIP) or _is_copy(mi):
			continue
		if AssetLanguage.is_other_language(mi, root, wanted):
			continue
		var box := GlbFlattener._relative(mi, root) * mi.get_aabb()
		out[1] = box if out[1].size == Vector3.ZERO else out[1].merge(box)
		if box.size.x * box.size.y > out[0].size.x * out[0].size.y:
			out[0] = box
	for node: Node in gone:
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.free()
	out[0] = _lowest_line(out[0])
	return out


## Letters copied for the mid and far stage.
static func _is_copy(node: Node) -> bool:
	return String(node.name).contains("_kopie")


## An upright sign and the line above the door in one mesh: only the line counts. A single
## word in large letters is far wider than high and stays whole.
static func _lowest_line(box: AABB) -> AABB:
	if box.size.y > LINE_M * 2.0 and box.size.x < box.size.y * 2.0:
		box.size.y = LINE_M * 0.5
	return box
