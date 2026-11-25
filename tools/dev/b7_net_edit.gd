extends RefCounted
## B7: Eingriffe ins Netz von Neontal (Ränder kürzen, Stummel entfernen, Lücken schließen).
## Reine Datenfunktionen auf [MapData]; aufgerufen von `b7_neontal_v2.gd`.

const STUB_MAX_LEN := 100.0
const GAP := 4.0
## Knoten und Segmente der Nordbrücke (Broadway-Brücke) im Basisstand.
const BRIDGE_STUB_ID := 61
const BRIDGE_ID := 201
const BROADWAY_ID := 62


static func node_by_id(map: MapData, id: int) -> Dictionary:
	for n: Dictionary in map.nodes:
		if int(n["id"]) == id:
			return n
	return {}


static func seg_by_id(map: MapData, id: int) -> Dictionary:
	for s: Dictionary in map.segments:
		if int(s["id"]) == id:
			return s
	return {}


static func next_node_id(map: MapData) -> int:
	var top := 0
	for n: Dictionary in map.nodes:
		top = maxi(top, int(n["id"]))
	return top + 1


## Alle Linien, die [rect] verlassen, an dessen Rand abschneiden. Liefert die neuen Enden.
static func trim_tails(map: MapData, rect: Rect2) -> Array[Vector2]:
	var ends: Array[Vector2] = []
	var keep: Array[Dictionary] = []
	for s: Dictionary in map.segments:
		var pts := line_of(map, s)
		var cut := -1
		for i: int in pts.size():
			if not rect.has_point(Vector2(pts[i].x, pts[i].z)):
				cut = i
				break
		if cut < 0:
			keep.append(s)
		elif cut >= 1:
			var e := _exit(pts[cut - 1], pts[cut], rect)
			var id := next_node_id(map)
			map.nodes.append({"id": id, "x": e.x, "z": e.z, "y": e.y})
			var inner: Array = []
			for k: int in range(1, cut):
				inner.append([pts[k].x, pts[k].z, pts[k].y])
			s["points"] = inner
			s["b"] = id
			keep.append(s)
			ends.append(Vector2(e.x, e.z))
	map.segments = keep
	prune_nodes(map)
	return ends


## Vollständige Linie eines Segments als Vector3 (x, y = Höhe, z), Enden eingeschlossen.
static func line_of(map: MapData, s: Dictionary) -> Array[Vector3]:
	var a := node_by_id(map, int(s["a"]))
	var b := node_by_id(map, int(s["b"]))
	var out: Array[Vector3] = [Vector3(a["x"], a["y"], a["z"])]
	for q: Array in s["points"]:
		out.append(Vector3(q[0], q[2], q[1]))
	out.append(Vector3(b["x"], b["y"], b["z"]))
	return out


## Schnittpunkt der Strecke [inside] -> [outside] mit dem Rand von [rect].
static func _exit(inside: Vector3, outside: Vector3, rect: Rect2) -> Vector3:
	var t := 1.0
	var d := outside - inside
	for axis: int in [0, 2]:
		var lo: float = rect.position.x if axis == 0 else rect.position.y
		var hi: float = rect.end.x if axis == 0 else rect.end.y
		if d[axis] > 0.0 and outside[axis] > hi:
			t = minf(t, (hi - inside[axis]) / d[axis])
		elif d[axis] < 0.0 and outside[axis] < lo:
			t = minf(t, (lo - inside[axis]) / d[axis])
	var e := inside + d * t
	return Vector3(snappedf(e.x, 0.01), snappedf(e.y, 0.01), snappedf(e.z, 0.01))


## Knoten ohne Segment löschen.
static func prune_nodes(map: MapData) -> void:
	var used := {}
	for s: Dictionary in map.segments:
		used[int(s["a"])] = true
		used[int(s["b"])] = true
	var keep: Array[Dictionary] = []
	for n: Dictionary in map.nodes:
		if used.has(int(n["id"])):
			keep.append(n)
	map.nodes = keep


## Nordbrücke an den Anfang von Broadway setzen (dort ist sie angeschlossen) und das
## Dreimeterstück davor entfernen. Das Tor „Nordbrücke“ rückt auf dieselbe x-Lage.
static func fix_bridge(map: MapData) -> void:
	var bridge := seg_by_id(map, BRIDGE_ID)
	var broadway := seg_by_id(map, BROADWAY_ID)
	if bridge.is_empty() or broadway.is_empty():
		return
	var start := node_by_id(map, int(broadway["a"]))
	var north := node_by_id(map, int(bridge["a"]))
	north["x"] = start["x"]
	bridge["b"] = int(broadway["a"])
	var kept: Array[Dictionary] = []
	for s: Dictionary in map.segments:
		if int(s["id"]) != BRIDGE_STUB_ID:
			kept.append(s)
	map.segments = kept
	prune_nodes(map)
	for g: Dictionary in map.gates:
		if str(g["name"]) == "Nordbrücke":
			g["x"] = start["x"]


## Kleine Teile (kürzer als [constant STUB_MAX_LEN]), die nicht am größten Verbund hängen.
## Liefert die Zahl der entfernten Segmente.
static func drop_islands(map: MapData) -> int:
	var idx := MapGeometry.node_index(map)
	var parent := {}
	var ordered := MapCheck._unite_polylines(map, idx, parent)
	var drivable: Array[Dictionary] = []
	for s: Dictionary in map.segments:
		if MapCheck._drivable(s) and MapGeometry.polyline(s, idx).size() >= 2:
			drivable.append(s)
	var size := {}
	var length := {}
	var roots: Array[String] = []
	for i: int in ordered.size():
		var r := MapCheck._find(parent, str(ordered[i]["root"]))
		roots.append(r)
		size[r] = int(size.get(r, 0)) + 1
		length[r] = float(length.get(r, 0.0)) + _length(MapGeometry.polyline(drivable[i], idx))
	var main := ""
	for r: String in size:
		if main.is_empty() or int(size[r]) > int(size[main]):
			main = r
	var drop := {}
	for i: int in drivable.size():
		if roots[i] != main and float(length[roots[i]]) < STUB_MAX_LEN:
			drop[int(drivable[i]["id"])] = true
	var kept: Array[Dictionary] = []
	for s: Dictionary in map.segments:
		if not drop.has(int(s["id"])):
			kept.append(s)
	map.segments = kept
	prune_nodes(map)
	return drop.size()


static func _length(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i: int in line.size() - 1:
		sum += line[i].distance_to(line[i + 1])
	return sum


## Zwei lose Enden verschiedener Segmente näher als [constant GAP]: zu einem Knoten machen.
static func close_gaps(map: MapData) -> int:
	var deg := {}
	for s: Dictionary in map.segments:
		deg[int(s["a"])] = int(deg.get(int(s["a"]), 0)) + 1
		deg[int(s["b"])] = int(deg.get(int(s["b"]), 0)) + 1
	var ends: Array[Dictionary] = []
	for n: Dictionary in map.nodes:
		if int(deg.get(int(n["id"]), 0)) == 1:
			ends.append(n)
	var merged := 0
	var gone := {}
	for i: int in ends.size():
		for j: int in range(i + 1, ends.size()):
			if gone.has(int(ends[i]["id"])) or gone.has(int(ends[j]["id"])):
				continue
			var d := Vector2(ends[i]["x"], ends[i]["z"]).distance_to(
				Vector2(ends[j]["x"], ends[j]["z"])
			)
			if (
				d > 0.0
				and d < GAP
				and not _same_segment(map, int(ends[i]["id"]), int(ends[j]["id"]))
			):
				_merge(map, int(ends[j]["id"]), int(ends[i]["id"]))
				gone[int(ends[j]["id"])] = true
				merged += 1
	prune_nodes(map)
	return merged


static func _same_segment(map: MapData, a: int, b: int) -> bool:
	for s: Dictionary in map.segments:
		if (int(s["a"]) == a and int(s["b"]) == b) or (int(s["a"]) == b and int(s["b"]) == a):
			return true
	return false


static func _merge(map: MapData, from: int, into: int) -> void:
	for s: Dictionary in map.segments:
		if int(s["a"]) == from:
			s["a"] = into
		if int(s["b"]) == from:
			s["b"] = into
