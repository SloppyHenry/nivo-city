class_name PartLayers
extends RefCounted
## Parts from different test sheets can have faces in the same place (z-fighting).
## At the same position the upper layer wins; the lower one loses those faces.

## Half a voxel (1.25 cm), as in the fit check.
const Q := 80.0
## [upper, lower]: who stays visible at the same position. Dress and overall lie over the
## top, normal trousers below it (see [method order]).
const PAIRS: Array = [
	["jacke", "oberteil"],
	["jacke", "hose"],
	["jacke", "schuhe"],
	["oberteil", "schuhe"],
	["hose", "schuhe"],
]
const OVER_TOP: Array[String] = ["kleid", "overall"]
## Outward offset per layer step (m): nearly coincident faces of different parts sit in a
## fixed order this way and don't flicker, not even in motion.
const LIFT := 0.0015
## Step per part (see [method rank]); head = body = 0.
const RANKS: Dictionary = {"kopf": 0, "schuhe": 1, "hose": 2, "oberteil": 3, "jacke": 4}


## Pairs for the current configuration, including head parts over the monitor
## (kopfteil_0 is the headwear, if any, and lies over the hair).
static func order(parts: Dictionary, keys: Array) -> Array:
	var out: Array = PAIRS.duplicate()
	if str(parts.get("hose", "")) in OVER_TOP:
		out.append(["hose", "oberteil"])
	else:
		out.append(["oberteil", "hose"])
	out.append(["kopfteil_0", "kopfteil_1"])
	for k: String in keys:
		if k.begins_with("kopfteil_"):
			out.append([k, "kopf"])
			out.append([k, "oberteil"])
			out.append([k, "jacke"])
	return out


## Applies [method order] to [param meshes] (key → ArrayMesh) and returns new meshes.
static func resolve(parts: Dictionary, meshes: Dictionary) -> Dictionary:
	var out: Dictionary = meshes.duplicate()
	var hat := str(parts.get("kopfbedeckung", "keine"))
	if AvatarCatalog.COVERING.has(hat) and out.has("kopfteil_0") and out.has("kopfteil_1"):
		out["kopfteil_1"] = under_hat(out["kopfteil_1"], out["kopfteil_0"])
	for pair: Array in order(parts, meshes.keys()):
		if out.has(pair[0]) and out.has(pair[1]):
			out[pair[1]] = without(out[pair[1]], cells(out[pair[0]]))
	var accs: Array = out.keys().filter(func(k: String) -> bool: return k.begins_with("acc_"))
	accs.sort()
	for key: String in out:
		var step := rank(parts, key, accs)
		if step > 0:
			out[key] = lifted(out[key], step * LIFT)
	return out


## Layer step: dress/overall over the top, head parts (hair, hat) and accessories
## outermost (each accessory its own step in [param accs]),
## kopfteil_0 (headwear) over kopfteil_1.
static func rank(parts: Dictionary, key: String, accs: Array = []) -> int:
	if key == "hose" and str(parts.get("hose", "")) in OVER_TOP:
		return 4
	if key.begins_with("kopfteil_"):
		return 7 - mini(key.trim_prefix("kopfteil_").to_int(), 2)
	if key.begins_with("acc_"):
		return 8 + maxi(accs.find(key), 0)
	return int(RANKS.get(key, 0))


## Copy of [param mesh] with every vertex moved by [param amount] along the averaged normal of all
## vertices at the same position (so cube edges don't tear open).
static func lifted(mesh: ArrayMesh, amount: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nor: Variant = arrays[Mesh.ARRAY_NORMAL]
		if nor is PackedVector3Array and (nor as PackedVector3Array).size() == pos.size():
			arrays[Mesh.ARRAY_VERTEX] = _push(pos, nor as PackedVector3Array, amount)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
		out.surface_set_name(s, mesh.surface_get_name(s))
	return out


static func _push(
	pos: PackedVector3Array, nor: PackedVector3Array, amount: float
) -> PackedVector3Array:
	var sum := {}
	for i: int in pos.size():
		var k := Vector3i((pos[i] * 10000.0).round())
		sum[k] = (sum.get(k, Vector3.ZERO) as Vector3) + nor[i]
	var out := PackedVector3Array(pos)
	for i: int in pos.size():
		var n: Vector3 = sum[Vector3i((pos[i] * 10000.0).round())]
		if n.length_squared() > 1e-8:
			out[i] = pos[i] + n.normalized() * amount
	return out


## Column edge (m) for [method under_hat]: two voxels.
const COLUMN := 0.05


## Copy of the hair [param hair] without the triangles that lie in a column (± one column) of
## the covering headwear [param hat] above its lowest point there. The Blender `_unter_hut`
## hair partly pokes through the headwear (ponytail or braid roots over a bandana);
## this way it only emerges below the rim.
static func under_hat(hair: ArrayMesh, hat: ArrayMesh) -> ArrayMesh:
	var floor_of := {}
	for s: int in hat.get_surface_count():
		for v: Vector3 in hat.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var k := _column(v)
			floor_of[k] = minf(float(floor_of.get(k, INF)), v.y)
	var taken := {}
	for s: int in hair.get_surface_count():
		var arrays: Array = hair.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, idx.size(), 3):
			var c: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0
			if c.y > _floor_near(floor_of, _column(c)):
				taken[_cell(pos, idx, t)] = true
	return without(hair, taken)


static func _column(v: Vector3) -> Vector2i:
	return Vector2i(roundi(v.x / COLUMN), roundi(v.z / COLUMN))


## Lowest headwear point in column [param k] and its eight neighbors.
static func _floor_near(floor_of: Dictionary, k: Vector2i) -> float:
	var low := INF
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			low = minf(low, float(floor_of.get(k + Vector2i(dx, dz), INF)))
	return low


## Face centroids in the grid.
static func cells(mesh: ArrayMesh) -> Dictionary:
	var found := {}
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, idx.size(), 3):
			found[_cell(pos, idx, t)] = true
	return found


## Copy of [param mesh] without the triangles whose centroid lies in [param taken].
static func without(mesh: ArrayMesh, taken: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	var changed := false
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t: int in range(0, idx.size(), 3):
			if not taken.has(_cell(pos, idx, t)):
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		changed = changed or keep.size() != idx.size()
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var n: int = out.get_surface_count() - 1
		out.surface_set_material(n, mesh.surface_get_material(s))
		out.surface_set_name(n, mesh.surface_get_name(s))
	return out if changed else mesh


static func _cell(pos: PackedVector3Array, idx: PackedInt32Array, t: int) -> Vector3i:
	var c: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) * (Q / 3.0)
	return Vector3i(roundi(c.x), roundi(c.y), roundi(c.z))
