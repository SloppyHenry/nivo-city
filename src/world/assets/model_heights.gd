class_name ModelHeights
extends RefCounted
## Height of a building model (height of its bounding box in m, without interior and far
## meshes). Used by the navigation map for models the built-in table lacks, so maps with their
## own models work without running a tool (docs/concepts/PHASE4_MOBIL.md), and by
## `tools/dev/karten/modell_hoehen.gd` to write that table.

static var _cache: Dictionary = {}


## Height of model [param key] ("group/model"); NAN if it cannot be loaded. Measured once.
static func of(key: String) -> float:
	if _cache.has(key):
		return _cache[key]
	var height := measure(key)
	_cache[key] = height
	return height


static func measure(key: String) -> float:
	var path := BuildingAssets.path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		return NAN
	var scene := load(path) as PackedScene
	if scene == null:
		return NAN
	var root := scene.instantiate() as Node3D
	if root == null:
		return NAN
	var top := -INF
	var bottom := INF
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var vi := node as MeshInstance3D
		var n := String(vi.name)
		if n.ends_with(CityBuildings.INNEN) or n.ends_with(CityBuildings.FERN):
			continue
		var box := _global(vi, root) * vi.get_aabb()
		top = maxf(top, box.end.y)
		bottom = minf(bottom, box.position.y)
	root.free()
	return snappedf(top - bottom, 0.5) if top > bottom else NAN


static func _global(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf
