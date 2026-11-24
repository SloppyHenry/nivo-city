class_name LaneRouter
extends RefCounted
## Routenwahl im [LaneNet] (E4 S3.3c): Jedes Auto hat eine Ziel-Spur aus einem
## festen Vorrat ([constant GOALS] Spuren) und nimmt an jeder Gabelung das
## Stück mit dem kürzesten Restweg (Dijkstra rückwärts, je Ziel einmal
## berechnet). Am Ziel wird ein neues gewürfelt. Mit [constant WANDER] fährt
## es zufällig weiter, damit nicht alle dieselbe Straße nehmen. Spuren, von
## denen das Ziel unerreichbar ist, verwerfen das Ziel.

const GOALS := 48
const WANDER := 0.15

var net: LaneNet
var goals := PackedInt32Array()
var _lanes := PackedInt32Array()
var _prev: Array[PackedInt32Array] = []
var _dist := {}


static func create(p_net: LaneNet, rng: RandomNumberGenerator) -> LaneRouter:
	var r := LaneRouter.new()
	r.net = p_net
	r._lanes = p_net.lane_indices()
	r._prev.resize(p_net.pieces.size())
	for i: int in p_net.pieces.size():
		for o: int in p_net.pieces[i].next:
			var arr := r._prev[o]
			arr.append(i)
			r._prev[o] = arr
	if r._lanes.is_empty():
		return r
	for _k: int in GOALS:
		r.goals.append(r._lanes[rng.randi_range(0, r._lanes.size() - 1)])
	return r


## Zufällige Spur (Start, Notsprung).
func random_lane(rng: RandomNumberGenerator) -> int:
	if _lanes.is_empty():
		return -1
	return _lanes[rng.randi_range(0, _lanes.size() - 1)]


## Nächstes Stück nach [p] für [driver]; -1, wenn [p] keinen Nachfolger hat.
func choose(driver: LaneDriver, p: int) -> int:
	var options := net.pieces[p].next
	if options.is_empty():
		return -1
	if options.size() == 1:
		return options[0]
	if driver.goal < 0 or driver.goal == p:
		driver.goal = goals[driver.rng.randi_range(0, goals.size() - 1)]
	if driver.rng.randf() < WANDER:
		return options[driver.rng.randi_range(0, options.size() - 1)]
	var dist := distances(driver.goal)
	var best := options[0]
	for o: int in options:
		if dist[o] < dist[best]:
			best = o
	if is_inf(dist[best]):
		driver.goal = -1
		return options[driver.rng.randi_range(0, options.size() - 1)]
	return best


## Restweg je Stück bis zum Anfang von [goal] (INF = unerreichbar).
func distances(goal: int) -> PackedFloat32Array:
	if _dist.has(goal):
		return _dist[goal]
	var n := net.pieces.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(INF)
	dist[goal] = 0.0
	var heap := MinHeap.new()
	heap.push(0.0, goal)
	while not heap.is_empty():
		var top := heap.pop()
		var d: float = top[0]
		var p: int = top[1]
		if d > dist[p]:
			continue
		for q: int in _prev[p]:
			var nd := d + net.pieces[q].length
			if nd < dist[q]:
				dist[q] = nd
				heap.push(nd, q)
	_dist[goal] = dist
	return dist


## Geschlossene Runde für die Menü-Kamera: von Spur [start] zur Spur [goal]
## und zurück, je kürzester Weg; Punkte (xz) etwa alle [step] m.
func loop_points(start: int, goal: int, step: float = 8.0) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for leg: Vector2i in [Vector2i(start, goal), Vector2i(goal, start)]:
		var dist := distances(leg.y)
		var p := leg.x
		var guard := 0
		while p != leg.y and guard < 2000 and not is_inf(dist[p]):
			for q: Vector3 in net.pieces[p].points:
				var v := Vector2(q.x, q.z)
				if out.is_empty() or out[out.size() - 1].distance_to(v) >= step:
					out.append(v)
			var best := -1
			for o: int in net.pieces[p].next:
				if best < 0 or dist[o] < dist[best]:
					best = o
			p = best
			guard += 1
			if p < 0:
				break
	return out
