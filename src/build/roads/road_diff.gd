class_name RoadDiff
extends RefCounted
## Difference between two network states ([MapState] with `nodes` and `segments`): the lines
## (xz) of all segments that exist in only one state or have changed.
## On undo/redo this gives the area for the partial rebuild.


## Lines of the segments changed from [a] to [b].
static func lines(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var ia := _index(a)
	var ib := _index(b)
	var sa := _segments(a)
	var sb := _segments(b)
	for id: int in sa:
		if not sb.has(id) or not _same(sa[id], ia, sb[id], ib):
			out.append(_line(sa[id], ia))
			if sb.has(id):
				out.append(_line(sb[id], ib))
	for id: int in sb:
		if not sa.has(id):
			out.append(_line(sb[id], ib))
	out.append_array(_plazas(a, b))
	return out


## Outlines (boxes) of the squares and roundabouts that exist in only one state.
static func _plazas(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for pair: Array in [[a, b], [b, a]]:
		var other: Array = (pair[1] as Dictionary).get("plazas", [])
		for p: Dictionary in (pair[0] as Dictionary).get("plazas", []):
			if not other.has(p):
				var c := Vector2(float(p["x"]), float(p["z"]))
				var r := Vector2(float(p["rx"]), float(p["ry"]))
				var x := Vector2(r.x, 0.0)
				var y := Vector2(0.0, r.y)
				out.append(PackedVector2Array([c - x, c + x]))
				out.append(PackedVector2Array([c - y, c + y]))
	return out


static func _same(x: Dictionary, ix: Dictionary, y: Dictionary, iy: Dictionary) -> bool:
	return (
		str(x["class"]) == str(y["class"])
		and str(x["kind"]) == str(y["kind"])
		and _line(x, ix) == _line(y, iy)
	)


static func _line(seg: Dictionary, idx: Dictionary) -> PackedVector2Array:
	return MapGeometry.polyline(seg, idx)


static func _segments(state: Dictionary) -> Dictionary:
	var out := {}
	for s: Dictionary in state.get("segments", []):
		out[int(s["id"])] = s
	return out


static func _index(state: Dictionary) -> Dictionary:
	var idx := {}
	for n: Dictionary in state.get("nodes", []):
		idx[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	return idx
