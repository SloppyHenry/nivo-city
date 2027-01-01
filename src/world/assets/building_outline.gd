class_name BuildingOutline
extends RefCounted
## What a large model has on the ground: its parts at body height as polygons, cut by Rust
## ([code]SolidShapeNative.ground_plan[/code]). Courts, passages and the ground below cables and
## bridge decks stay free. Collision, camera, city map and the house and road tools use it
## through [method GlbPlacement.outlines]. Smaller models keep their footprint. Stored in
## [BuildingMeta], so the dedicated server has it too.

## Longest side (m) from which a model gets parts.
const LARGE := 40.0
## Parts that fill more of the bounding rectangle than this say nothing new.
const FULL := 0.9
## What the cut leaves of a part below this size (m²) is dropped.
const SMALL := 0.2
## Height band (m): above slabs and steps, up to what a figure needs.
const BAND := Vector2(0.5, 2.0)

## key -> parts (model space, xz).
static var _cache: Dictionary[String, Array] = {}


## Parts of [param key] ("group/model") in model space (xz); empty = the footprint counts.
static func of(key: String) -> Array[PackedVector2Array]:
	if not _cache.has(key):
		_cache[key] = decode(BuildingMeta.stored(key).get(BuildingMeta.PARTS, []) as Array)
	return _cache[key]


## Whether [param key] is large and has no outline of its own yet.
static func wanted(key: String) -> bool:
	var group := key.get_slice("/", 0)
	if group == IslandPlanner.GROUP or key.begins_with(RideModel.GROUP):
		return false  # true ground plan in the model
	if SolidShapes.wanted(key) and not SolidShapes.GATES.has(key):
		return false
	var size := BuildingAssets.aabb(key).size
	return maxf(size.x, size.z) >= LARGE


## Cuts the parts of [param key] anew from its GLB; empty if the rectangle says the same.
static func cut(key: String) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if not wanted(key) or not FileAccess.file_exists(BuildingAssets.path(key)):
		return out
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var mesh := GlbFlattener.flatten(root, SolidShapes.SKIP + SolidShapes.BOOMS, true)
	root.free()
	var parts: Array[PackedVector2Array] = ClassDB.class_call_static(
		SolidShapes.NATIVE, &"ground_plan", mesh.get_faces(), BAND.x, BAND.y
	)
	# Like the footprint without the steps and canopies in front of the facade.
	var r := BuildingAssets.rect(key)
	var c := r.end
	var plot := PackedVector2Array(
		[r.position, Vector2(c.x, r.position.y), c, Vector2(r.position.x, c.y)]
	)
	var area := 0.0
	for part: PackedVector2Array in parts:
		for cut_part: PackedVector2Array in Geometry2D.intersect_polygons(part, plot):
			var size := absf(GlbPlacement._area(cut_part))
			if size >= SMALL:
				area += size
				out.append(cut_part)
	if area > FULL * r.get_area():
		out.clear()
	return out


## JSON-safe: x, z in turn per part.
static func encode(parts: Array[PackedVector2Array]) -> Array:
	var out: Array = []
	for part: PackedVector2Array in parts:
		var flat: Array[float] = []
		for v: Vector2 in part:
			flat.append_array([snappedf(v.x, 0.01), snappedf(v.y, 0.01)])
		out.append(flat)
	return out


static func decode(raw: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for flat: Array in raw:
		var part := PackedVector2Array()
		for i: int in range(0, flat.size(), 2):
			part.append(Vector2(flat[i], flat[i + 1]))
		out.append(part)
	return out
