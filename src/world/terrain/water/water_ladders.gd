class_name WaterLadders
extends RefCounted
## Ladders down quay walls (map key `gelaende.wasserbau.leitern`): set in the editor on an edge
## between land and water, climbed with the use key ([WorksLadder]), and the way out for
## passers-by in the water. Each is {"at" (Vector2, on the edge), "yaw" (rad, towards the water,
## 0 = +z), "krone" (top of the wall), "pegel"}. The look: [WaterLadderMesh].

const MAX := 512
## The pointer finds an edge this close (m); a ladder is picked for removal from this close.
const REACH := 8.0
const PICK := 3.0
## Lowest and highest wall (m) above the water a ladder is for.
const LOWEST := 0.5
const HIGHEST := 25.0
## The figure hangs this far in front of the wall and stands this far behind its edge (m).
const HANG := 0.42
const BEHIND := 0.75
## Directions and step (m) of the search, and the circle that tells which way the water lies.
const RAYS := 48
const STEP := 0.25
const AROUND := 0.6


## The ladder for pointer [param p] on the closest edge of the water; {} without one.
static func place(p: Vector2) -> Dictionary:
	var wet := WaterQuery.at(p).wet()
	var best := REACH
	var edge := Vector2.INF
	for k: int in RAYS:
		var dir := Vector2.from_angle(TAU * k / RAYS)
		var r := STEP
		while r < best + STEP:
			if WaterQuery.at(p + dir * r).wet() != wet:
				var at := _between(p + dir * (r - STEP), p + dir * r, wet)
				if p.distance_to(at) < best:
					best = p.distance_to(at)
					edge = at
				break
			r += STEP
	return {} if edge == Vector2.INF else _at(edge)


## Halves the way from [param a] to [param b] until the edge is met.
static func _between(a: Vector2, b: Vector2, wet: bool) -> Vector2:
	for i: int in 6:
		var mid := (a + b) * 0.5
		if WaterQuery.at(mid).wet() == wet:
			a = mid
		else:
			b = mid
	return (a + b) * 0.5


static func _at(edge: Vector2) -> Dictionary:
	var out := Vector2.ZERO
	for k: int in RAYS:
		var dir := Vector2.from_angle(TAU * k / RAYS)
		if WaterQuery.at(edge + dir * AROUND).wet():
			out += dir
	if out.length() < 1.0:
		return {}
	out = out.normalized()
	var water := WaterQuery.at(edge + out * AROUND)
	var land := WaterQuery.at(edge - out * BEHIND)
	var high := land.bed - water.level
	if not water.wet() or land.wet() or high < LOWEST or high > HIGHEST:
		return {}
	return {"at": edge, "yaw": atan2(out.x, out.y), "krone": land.bed, "pegel": water.level}


## Index of the ladder in [param list] closest to [param p] within [param reach] m; -1 if none.
static func index_near(list: Array[Dictionary], p: Vector2, reach: float) -> int:
	var best := -1
	var best_d := minf(reach, PICK)
	for i: int in list.size():
		var d := p.distance_to(list[i]["at"])
		if d < best_d:
			best_d = d
			best = i
	return best


## Origin on the edge of the wall, +z towards the water.
static func transform(l: Dictionary) -> Transform3D:
	var at: Vector2 = l["at"]
	return Transform3D(Basis(Vector3.UP, l["yaw"]), Vector3(at.x, l["krone"], at.y))


## What [WorksLadder] climbs: from the swimmer's height up to the quay.
static func to_climb(l: Dictionary) -> Dictionary:
	var low: float = float(l["pegel"]) - float(l["krone"]) - AvatarSwim.FLOAT
	var plan := {
		"at": [0.0, HANG],
		"blick": 180.0,
		"halte": [low, 0.0],
		"neben": [0.0, HANG + 0.1],
		"oben": [0.0, -BEHIND],
		"wasser": true,
	}
	return {"plan": plan, "place": transform(l), "site": ""}


static func encode(list: Array[Dictionary]) -> Array:
	var out: Array = []
	for l: Dictionary in list:
		var at: Vector2 = l["at"]
		var row: Array = [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]
		row.append(snappedf(rad_to_deg(l["yaw"]), 0.1))
		row.append_array([snappedf(l["krone"], 0.001), snappedf(l["pegel"], 0.001)])
		out.append(row)
	return out


## Ladders from map data [param v]; null for broken data.
static func decode(v: Variant) -> Variant:
	var out: Array[Dictionary] = []
	if not v is Array or (v as Array).size() > MAX:
		return null
	for row: Variant in v as Array:
		if not row is Array or (row as Array).size() != 5:
			return null
		for x: Variant in row as Array:
			if not (x is float or x is int) or not is_finite(x) or absf(x) > MapData.LIMIT:
				return null
		var l := {"at": Vector2(row[0], row[1]), "yaw": deg_to_rad(row[2])}
		l["krone"] = float(row[3])
		l["pegel"] = float(row[4])
		if l["krone"] - l["pegel"] < 0.0 or l["krone"] - l["pegel"] > HIGHEST + 1.0:
			return null
		out.append(l)
	return out
