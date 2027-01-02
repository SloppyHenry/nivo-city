extends RefCounted
## The ways into a house model at street level, as its entrances and rooms tell. The catalog of
## interiors has to know all of them: only near a known door are the rooms loaded.

## A door this much higher than the lowest one (m) is on another floor.
const UPSTAIRS := 2.0
## A door leads into a room that begins this close (m) behind it.
const BEHIND := 1.0
## Entrances this close together (m) are one: a revolving door and the doors beside it.
const SAME := 1.2
## Start of the kinds of entrances for vehicles; they open for their cars only.
const GATE := "tor"


## Entrances ([method BuildingEntrances.read]) of [param root_node] a figure can use, one per
## place, in the order of the model: the main one comes first.
static func ways_in(root_node: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var low := INF
	for e: Dictionary in BuildingEntrances.read(root_node):
		if str(e["art"]).begins_with(GATE) or not leads_in(root_node, e):
			continue
		if not out.any(func(o: Dictionary) -> bool: return gap(o["pos"], e["pos"]) < SAME):
			out.append(e)
			low = minf(low, (e["pos"] as Vector3).y)
	return out.filter(func(e: Dictionary) -> bool: return (e["pos"] as Vector3).y < low + UPSTAIRS)


## Whether a listed room begins behind entrance [param e]; some doors only belong to the front.
static func leads_in(root_node: Node3D, e: Dictionary) -> bool:
	var rooms: Variant = GlbMeta.json_extra(root_node, "raeume")
	var pos: Vector3 = e["pos"]
	var dir: Vector2 = e["dir"]
	var at := Vector2(pos.x, pos.z) - dir * BEHIND
	for r: Dictionary in rooms if rooms is Array else []:
		var x: Array = r["x"]
		var y: Array = r["y"]
		var box := Rect2(x[0], -float(y[1]), float(x[1]) - float(x[0]), float(y[1]) - float(y[0]))
		if absf(float(r.get("boden_z", 0.0)) - pos.y) < UPSTAIRS and box.grow(0.3).has_point(at):
			return true
	return false


## Distance on the ground (m).
static func gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
