extends SceneTree
## Works out the ways of the staff ([StaffPlan]) between the places of their rounds and writes
## `native/rust/src/staff/staff_ways.json`: with the real collision of the building and its
## furniture and the movement of a player's figure, so nobody walks through walls or furniture.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/staff_ways.gd [key,key…]
## Afterwards build the native library again. Ends with "DIENSTWEGE ERGEBNIS ok|<n> Fehler".

const HOUSE := preload("res://tools/dev/innenraum/bewegung_haus.gd")
const FLOOD := preload("res://tools/dev/innenraum/innen_flut.gd")
const FILE := "res://native/rust/src/staff/staff_ways.json"
const PLAN := "res://native/rust/src/staff/staff.json"
const GRID := 0.15
## A place may lie so far (m) from what the list says, a seat's way may begin so far away.
const SLACK := 0.7
const SEAT_SLACK := 1.3
const CELLS := 60000
## Two points count as the same (m).
const SAME := 0.16

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var last := "" if args.is_empty() else args[args.size() - 1]
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var ways: Dictionary = old if old is Dictionary else {}
	for key: String in plan:
		if last.contains("/") and not last.begins_with("res://") and not key in last.split(","):
			continue
		var h := HOUSE.new()
		await h.build(self, key)
		var list: Array = []
		for i: int in (plan[key] as Array).size():
			list.append(
				_round(h, plan[key][i]["round"], "%s %d %s" % [key, i, plan[key][i]["job"]])
			)
		ways[key] = list
		h.drop()
		await physics_frame
	var text := JSON.stringify(ways, "", true)
	FileAccess.open(FILE, FileAccess.WRITE).store_string(text.replace("]],[[", "]],\n[[") + "\n")
	print("DIENSTWEGE ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	quit(0 if _bad == 0 else 1)


func _fault(text: String) -> void:
	_bad += 1
	print("FEHLER ", text)


## The legs of one person: [{at, way}].
func _round(h: HOUSE, stops: Array, label: String) -> Array:
	var feet: Array[Vector3] = []
	var out: Array = []
	for s: Dictionary in stops:
		var at := Vector3(s["at"][0], s["at"][1], s["at"][2])
		var foot := _free(h, at, s.get("seat", false))
		if foot == Vector3.INF:
			_fault("%s: kein Platz bei %s" % [label, at])
			foot = at
		elif not s.get("seat", false):
			var off := Vector2(foot.x - at.x, foot.z - at.z).length()
			if off > 0.25:
				print("  %s: %s um %.2f m verschoben" % [label, at, off])
		feet.append(foot)
	for i: int in stops.size():
		var s: Dictionary = stops[i]
		var next := (i + 1) % stops.size()
		var at := feet[i]
		var way: Array[Vector3] = []
		if not _same_place(s, stops[next]):
			way = _way(h, feet[i], feet[next])
			if way.is_empty():
				_fault("%s: kein Weg von %s nach %s" % [label, feet[i], feet[next]])
			way.pop_back()
			if s.get("seat", false):
				way.push_front(feet[i])
			if stops[next].get("seat", false):
				way.append(feet[next])
		if s.get("seat", false):
			at = Vector3(s["at"][0], at.y, s["at"][2])
		var leg := {"at": _raw(at), "way": way.map(_raw)}
		if s.get("seat", false):
			leg["beside"] = _raw(feet[i])
		out.append(leg)
	return out


func _same_place(a: Dictionary, b: Dictionary) -> bool:
	return a["at"] == b["at"]


func _raw(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


## The free spot nearest to [param at]; INF without one.
func _free(h: HOUSE, at: Vector3, seat: bool) -> Vector3:
	var most := SEAT_SLACK if seat else SLACK
	var r := 0.0
	while r <= most:
		for k: int in 1 if r == 0.0 else 16:
			var p := at + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 16.0)
			var y: Variant = InteriorBody.floor_at(h.space, p, at.y + 0.3)
			if y == null or absf(float(y) - at.y) > 0.75 or seat and float(y) > at.y - 0.25:
				continue
			p.y = y
			if InteriorWalk.fit(h.space, p) >= InteriorBody.RADIUS:
				return p
		r += 0.05
	return Vector3.INF


## Corners from [param from] to [param to], the last one is [param to]; empty without a way.
func _way(h: HOUSE, from: Vector3, to: Vector3) -> Array[Vector3]:
	if _straight(h, from, to):
		return [to]
	var flood := FLOOD.new(GRID)
	flood.limit = CELLS
	var hit := {}
	flood.fill(
		h.space,
		[from] as Array[Vector3],
		func(p: Vector3) -> bool:
			if hit.is_empty() and p.distance_to(to) < GRID * 1.5 and _straight(h, p, to):
				hit["at"] = p
			return hit.is_empty() and absf(p.y - from.y) < 1.2
	)
	if hit.is_empty():
		var close := Vector3.INF
		for p: Vector3 in flood.cells.values():
			if p.distance_to(to) < close.distance_to(to):
				close = p
		print("  %d Punkte erreicht, am nächsten %s" % [flood.cells.size(), close])
		return []
	# The last spot is not in the list itself: from the cell next to it.
	var best := Vector3i.MAX
	var near := INF
	for k: Vector3i in flood.cells:
		var far: float = (flood.cells[k] as Vector3).distance_to(hit["at"])
		if far < near and _straight(h, flood.cells[k], hit["at"]):
			near = far
			best = k
	var line: Array[Vector3] = flood.path(best)
	line.append(hit["at"])
	line.append(to)
	return _pulled(h, line)


## [param line] without the corners one can cut.
func _pulled(h: HOUSE, line: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var i := 0
	while i < line.size() - 1:
		var j := line.size() - 1
		while j > i + 1 and not _straight(h, line[i], line[j]):
			j -= 1
		out.append(line[j])
		i = j
	return out


## Whether a figure gets from [param a] straight to [param b].
func _straight(h: HOUSE, a: Vector3, b: Vector3) -> bool:
	var p := a
	var way := Vector3(b.x - a.x, 0, b.z - a.z)
	var steps := maxi(ceili(way.length() / 0.1), 1)
	for i: int in steps:
		p = InteriorBody.move(h.space, p, p + way / steps)
		if (
			Vector2(p.x - a.x, p.z - a.z).distance_to(Vector2(way.x, way.z) * (i + 1) / steps)
			> 0.05
		):
			return false
	return p.distance_to(b) < SAME
