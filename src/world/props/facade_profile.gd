class_name FacadeProfile
extends RefCounted
## Height-sliced extent of a building's near mesh: per [constant SLICE] m of
## height the xz bounding box of all vertices (Godot local). Used to push signs
## out past balconies, canopies and ledges that stick out over the footprint.

const SLICE := 0.5

static var _cache: Dictionary = {}


## Per slice index: Rect2 of local xz; missing slice = no geometry.
static func slices(key: String) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var out := {}
	var mesh: ArrayMesh = BuildingAssets.near_mesh(key)
	if mesh != null:
		for s: int in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var i := floori(v.y / SLICE)
				var p := Vector2(v.x, v.z)
				out[i] = (out[i] as Rect2).expand(p) if out.has(i) else Rect2(p, Vector2.ZERO)
	_cache[key] = out
	return out


## How far (m) the building reaches past world point [mid] along world [normal]
## between world heights [y0] and [y1]; 0 if nothing sticks out.
static func overhang(b: GlbPlacement, mid: Vector3, normal: Vector3, y0: float, y1: float) -> float:
	var sl := slices(b.group + "/" + b.model)
	if sl.is_empty():
		return 0.0
	var inv := b.transform.affine_inverse()
	var m := inv * mid
	var n3 := inv.basis * normal
	var n := Vector2(n3.x, n3.z).normalized()
	var base := m.x * n.x + m.z * n.y
	var oy := b.transform.origin.y
	var best := 0.0
	for i: int in range(floori((y0 - oy) / SLICE), floori((y1 - oy) / SLICE) + 1):
		if not sl.has(i):
			continue
		var r: Rect2 = sl[i]
		var x := r.end.x if n.x > 0.0 else r.position.x
		var z := r.end.y if n.y > 0.0 else r.position.y
		best = maxf(best, x * n.x + z * n.y - base)
	return best
