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
	return null if str(raw).is_empty() else JSON.parse_string(str(raw))


## The GLB's LOD table: {"nah": …, "fern": …, "fern_ab_m": …,
## "voxel_fern_m": …}; empty if the GLB has none.
static func lod(root: Node) -> Dictionary:
	var raw: Variant = extras(root).get(&"lod_json", "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw as Dictionary if raw is Dictionary else {}
	var parsed: Variant = JSON.parse_string(raw as String)
	return parsed as Dictionary if parsed is Dictionary else {}


## Widest cornice overhang of the cozy buildings past their plot (m).
const PLOT_TRIM := 1.125


## [param box] cut to the generator plot: the bounds of [param foot] (`grundriss_json`, Blender xy)
## if given, else the root extras `links_m`, `breite_m`, `vorne_m`, `tiefe_m`. Cornices and other
## trim may reach past it; each side is cut back by at most [constant PLOT_TRIM], never inside the plot
## (older overhangs such as pagoda roofs keep their room). [param box] unchanged without either.
static func plot(root: Node, box: AABB, foot: PackedVector2Array) -> AABB:
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	if foot.size() >= 3:
		lo = Vector2(INF, INF)
		hi = -lo
		for p: Vector2 in foot:
			var g := Vector2(p.x, -p.y)
			lo = lo.min(g)
			hi = hi.max(g)
	else:
		var e := extras(root)
		var w := float(e.get(&"breite_m", 0.0))
		var d := float(e.get(&"tiefe_m", 0.0))
		if w <= 0.0 or d <= 0.0:
			return box
		lo = Vector2(float(e.get(&"links_m", -w * 0.5)), -float(e.get(&"vorne_m", d * 0.5)))
		hi = lo + Vector2(w, d)
	var x0 := box.position.x + clampf(lo.x - box.position.x, 0.0, PLOT_TRIM)
	var x1 := box.end.x - clampf(box.end.x - hi.x, 0.0, PLOT_TRIM)
	var z0 := box.position.z + clampf(lo.y - box.position.z, 0.0, PLOT_TRIM)
	var z1 := box.end.z - clampf(box.end.z - hi.y, 0.0, PLOT_TRIM)
	if x1 <= x0 or z1 <= z0:
		return box
	return AABB(Vector3(x0, box.position.y, z0), Vector3(x1 - x0, box.size.y, z1 - z0))


## Footprint (`grundriss_json`, Blender xy); empty without one.
static func footprint(root: Node) -> PackedVector2Array:
	var out := PackedVector2Array()
	var raw: Variant = json_extra(root, &"grundriss_json")
	if raw is Array:
		for v: Variant in raw:
			out.append(Vector2(float(v[0]), float(v[1])))
	return out


## Where a top attachment sits (`spitze_anschluss_json`); null without one.
static func anchor(root: Node) -> Variant:
	var raw: Variant = json_extra(root, &"spitze_anschluss_json")
	if not raw is Dictionary:
		return null
	var d: Dictionary = raw
	return Vector3(float(d["x_m"]), float(d["z_m"]), -float(d["y_m"]))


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
