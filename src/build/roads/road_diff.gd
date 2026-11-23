class_name RoadDiff
extends RefCounted
## Unterschied zweier Netz-Zustände ([MapState] mit `nodes` und `segments`): die Linien
## (xz) aller Segmente, die nur in einem Zustand vorkommen oder sich geändert haben.
## Daraus ergibt sich bei Rückgängig/Wiederholen die Fläche für den Teil-Neubau.


## Linien der geänderten Segmente von [a] nach [b].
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
