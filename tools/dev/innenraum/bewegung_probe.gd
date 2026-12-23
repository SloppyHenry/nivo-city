extends SceneTree
## Checks the indoor movement ([InteriorBody]) in the enterable buildings: random walks must
## not pass a wall, and the way to the highest reachable floor must work up and down at
## walking and running speed, also at 10 frames per second.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/bewegung_probe.gd [key,key…] [part/parts]

const HOUSE := preload("res://tools/dev/innenraum/bewegung_haus.gd")
const WALKS := 300
const WALK_STEPS := 60
## Step lengths of the random walks: walking and running at 60 Hz, and one long part.
const STRIDES: Array[float] = [0.03, 0.083, 0.12]
## name -> step length: walking and running at 60 and at 10 pictures per second.
const PACES := {"geh60": 0.03, "renn60": 0.083, "geh10": 0.18, "renn10": 0.5}
const HIP := Vector3.UP * InteriorBody.HIP
## Further down than this in one step is a fall (m).
const FALL := 0.55

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	args = args.slice(1) if not args.is_empty() and args[0].begins_with("res://") else args
	var part := Vector2i(0, 1)
	var only := PackedStringArray()
	for a: String in args:
		if a.count("/") == 1 and a.get_slice("/", 0).is_valid_int():
			part = Vector2i(int(a.get_slice("/", 0)), int(a.get_slice("/", 1)))
		else:
			only = a.split(",")
	var keys := only if not only.is_empty() else HOUSE.keys()
	for i: int in keys.size():
		if i % part.y != part.x:
			continue
		var house := HOUSE.new()
		if await house.build(self, keys[i]):
			_check(house)
		else:
			print("HAUS ", keys[i], " ohne freien Platz hinter der Tür")
		house.drop()
		await physics_frame
	print("BEWEGUNG ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	quit(0 if _bad == 0 else 1)


func _check(h: HOUSE) -> void:
	var f := h.flood()
	var spots: Array[Vector3] = []
	var goal := Vector3i.ZERO
	var top := -INF
	for k: Vector3i in f.cells:
		var p: Vector3 = f.cells[k]
		if InteriorWalk.fit(h.space, p) < InteriorBody.RADIUS:
			continue
		spots.append(p)
		if p.y > top + 0.1:
			top = p.y
			goal = k
	var r := _random_walks(h, spots)
	print("LAUF %s plätze %d %s" % [h.key, spots.size(), r])
	_bad += int(r["durch"])
	if top - h.starts[0].y < 0.6:
		return
	var way := f.path(goal)
	var back := way.duplicate()
	back.reverse()
	for pace: String in PACES:
		for route: Array in [["auf", way], ["ab", back]]:
			var w := _follow(h.space, route[1] as Array[Vector3], PACES[pace])
			if not w["da"] or w["sturz"] > 0:
				_bad += 1
			print("WEG %s %s %s %s" % [h.key, pace, route[0], w])


## Straight walks in random directions from free spots.
func _random_walks(h: HOUSE, spots: Array[Vector3]) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := {"schritte": 0, "durch": 0, "eng": 0, "sturz": 0, "steht": 0, "max_auf": 0.0}
	for i: int in WALKS:
		var p := spots[rng.randi() % spots.size()]
		var a := rng.randf() * TAU
		var way := Vector3(cos(a), 0, sin(a)) * STRIDES[i % STRIDES.size()]
		for j: int in WALK_STEPS:
			var q := InteriorBody.move(h.space, p, p + way)
			out["schritte"] += 1
			if _through(h.space, p, q):
				out["durch"] += 1
				print("DURCH %s %s -> %s" % [h.key, p, q])
			if InteriorWalk.fit(h.space, q) < InteriorBody.RADIUS:
				out["eng"] += 1
				if out["eng"] == 1:
					print("ENG %s %s -> %s" % [h.key, p, q])
			if q.y - p.y < -FALL:
				out["sturz"] += 1
				if out["sturz"] == 1:
					print("STURZ %s %s -> %s" % [h.key, p, q])
			if q.distance_to(p) < 0.002:
				out["steht"] += 1
			out["max_auf"] = maxf(out["max_auf"], q.y - p.y)
			p = q
			if not h.has(p):
				break
	return out


## Is there a wall between two places of the hip, whichever way round the step goes?
func _through(space: PhysicsDirectSpaceState3D, p: Vector3, q: Vector3) -> bool:
	var a := p + HIP
	var b := q + HIP
	var high := maxf(a.y, b.y)
	var up_a := Vector3(a.x, high, a.z)
	var up_b := Vector3(b.x, high, b.z)
	return _cut(space, a, b) and (_cut(space, a, up_a) or _cut(space, up_a, up_b))


func _cut(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	if a.distance_to(b) < 0.0005:
		return false
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()


## Walks along [param way] in steps of [param length], always toward a point a little ahead.
func _follow(space: PhysicsDirectSpaceState3D, way: Array[Vector3], length: float) -> Dictionary:
	var p := way[0]
	var i := 0
	var out := {"da": false, "steht": 0, "sturz": 0, "max_auf": 0.0, "max_ab": 0.0, "schritte": 0}
	var ideal := 0.0
	for k: int in way.size() - 1:
		ideal += Vector2(way[k + 1].x - way[k].x, way[k + 1].z - way[k].z).length()
	for n: int in int(ideal / length * 3.0) + 200:
		while i < way.size() - 1 and _flat(way[i] - p) < 0.2:
			i += 1
		var to := way[i] - p
		if i == way.size() - 1 and _flat(to) < 0.25:
			out["da"] = absf(to.y) < 0.6
			break
		var dir := Vector3(to.x, 0, to.z).normalized()
		var q := InteriorBody.move(space, p, p + dir * minf(length, _flat(to)))
		out["schritte"] += 1
		if _flat(q - p) < 0.002:
			out["steht"] += 1
		if p.y - q.y > maxf(FALL, length * 1.6):
			out["sturz"] += 1
		out["max_auf"] = maxf(out["max_auf"], q.y - p.y)
		out["max_ab"] = maxf(out["max_ab"], p.y - q.y)
		p = q
	if not out["da"]:
		out["bei"] = p.snapped(Vector3.ONE * 0.01)
		out["ziel"] = way[i].snapped(Vector3.ONE * 0.01)
	return out


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
