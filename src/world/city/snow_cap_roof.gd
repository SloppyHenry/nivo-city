class_name SnowCapRoof
extends RefCounted
## Finds upward faces of a building that lie under its own roof (lobby floors, desks, lift
## frames, porches): they get no snow cap. A grid holds the topmost height per cell; a spot is
## covered when it and everything around it within [constant REACH] m lies below something, so
## sills and ledges at the facade keep their snow. Pure (runs on worker threads).

const CELL := 0.4
const MAX_CELLS := 320
## Room (m) needed above a face to count as covered.
const ABOVE := 0.3
const REACH := 0.9
const FLAT := 0.35

var _low := Vector2.ZERO
var _cell := CELL
var _nx := 0
var _nz := 0
var _top := PackedFloat32Array()


## Reads the roof heights from the surface arrays [param surfaces].
func _init(surfaces: Array) -> void:
	var box := AABB()
	var first := true
	for arrays: Array in surfaces:
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			box = AABB(v, Vector3.ZERO) if first else box.expand(v)
			first = false
	_low = Vector2(box.position.x, box.position.z)
	_cell = maxf(CELL, maxf(box.size.x, box.size.z) / MAX_CELLS)
	_nx = int(box.size.x / _cell) + 1
	_nz = int(box.size.z / _cell) + 1
	_top.resize(_nx * _nz)
	_top.fill(-INF)
	for arrays: Array in surfaces:
		_read(arrays)


func _read(arrays: Array) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	var has_idx := idx != null and not (idx as PackedInt32Array).is_empty()
	var n: int = (idx as PackedInt32Array).size() if has_idx else v.size()
	for t: int in range(0, n - 2, 3):
		var a := v[idx[t]] if has_idx else v[t]
		var b := v[idx[t + 1]] if has_idx else v[t + 1]
		var c := v[idx[t + 2]] if has_idx else v[t + 2]
		var cr := (b - a).cross(c - a)
		if absf(cr.y) > FLAT * cr.length():
			_mark(a, b, c)


## Raises all cells whose middle lies in the triangle (seen from above).
func _mark(a: Vector3, b: Vector3, c: Vector3) -> void:
	var pa := (Vector2(a.x, a.z) - _low) / _cell
	var pb := (Vector2(b.x, b.z) - _low) / _cell
	var pc := (Vector2(c.x, c.z) - _low) / _cell
	var y := minf(a.y, minf(b.y, c.y))
	var x0 := maxi(0, ceili(minf(pa.x, minf(pb.x, pc.x)) - 0.5))
	var x1 := mini(_nx - 1, floori(maxf(pa.x, maxf(pb.x, pc.x)) - 0.5))
	var z0 := maxi(0, ceili(minf(pa.y, minf(pb.y, pc.y)) - 0.5))
	var z1 := mini(_nz - 1, floori(maxf(pa.y, maxf(pb.y, pc.y)) - 0.5))
	for z: int in range(z0, z1 + 1):
		for x: int in range(x0, x1 + 1):
			var i := z * _nx + x
			if _top[i] >= y:
				continue
			var p := Vector2(x + 0.5, z + 0.5)
			var s := (pb - pa).cross(p - pa)
			var t := (pc - pb).cross(p - pb)
			var u := (pa - pc).cross(p - pc)
			if (s >= 0.0 and t >= 0.0 and u >= 0.0) or (s <= 0.0 and t <= 0.0 and u <= 0.0):
				_top[i] = y


## Whether the face [param a], [param b], [param c] lies under the roof.
func covers(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var m := (a + b + c) / 3.0
	var inside := int(_is_deep(m))
	for corner: Vector3 in [a, b, c]:
		inside += int(_is_deep(m.lerp(corner, 0.65)))
	return inside >= 3


## Whether the building rises above the face or right next to it (a ledge on the facade, not
## the rim of the roof).
func beside(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var m := (a + b + c) / 3.0
	for k: int in 4:
		var d := Vector2.from_angle(k * PI / 2.0) * CELL
		if _is_below(m + Vector3(d.x, 0.0, d.y)):
			return true
	return _is_below(m)


func _is_deep(p: Vector3) -> bool:
	if not _is_below(p):
		return false
	for k: int in 8:
		var d := Vector2.from_angle(k * PI / 4.0) * REACH
		if not _is_below(p + Vector3(d.x, 0.0, d.y)):
			return false
	return true


func _is_below(p: Vector3) -> bool:
	var x := floori((p.x - _low.x) / _cell)
	var z := floori((p.z - _low.y) / _cell)
	if x < 0 or z < 0 or x >= _nx or z >= _nz:
		return false
	return _top[z * _nx + x] > p.y + ABOVE
