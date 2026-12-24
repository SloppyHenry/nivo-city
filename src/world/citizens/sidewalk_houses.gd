class_name SidewalkHouses
extends RefCounted
## Wide sidewalks past a house that stands out onto them: the crowd knows no walls, so the
## walking line keeps far enough off the house for people who step aside. Nothing changes
## where no house is near the line, where the line leads through a house (a passage) or where
## there is no room for the way around.

## Side step of the crowd (`MAX_SIDE`) plus half a body (`BODY_HALF`), and a little air (m).
const TOUCH := 1.2
const GAP := 1.4
## Free half width (m) a sidewalk needs: on a narrow one the line has nowhere to go.
const WIDE := 2.0
## Distance (m) between the points looked at along a line.
const STEP := 1.0


static func clear(walks: GraphSidewalks, houses: FootprintGrid) -> void:
	var g := walks.graph
	var count := g.nodes.size()
	for a: int in count:
		_step_off(walks, houses, a)
	for a: int in count:
		for b: int in (g.neighbors[a] as Array[int]).duplicate():
			if b > a and b < count and is_wide(g, a, b) and not _free(g, houses, a, b):
				_around(walks, houses, a, b)


## Whether link a-b runs along a wide sidewalk (not over a crossing).
static func is_wide(g: SidewalkGraph, a: int, b: int) -> bool:
	return minf(g.room[a], g.room[b]) >= WIDE and g.crossing_between(a, b) < 0


## A corner of the way too close to a house moves off it.
static func _step_off(walks: GraphSidewalks, houses: FootprintGrid, a: int) -> void:
	var g := walks.graph
	var at := g.nodes[a]
	if g.room[a] < WIDE or houses.blocks(Vector3(at.x, g.heights[a], at.y)):
		return
	var to := houses.push_out(at, GAP)
	if to == at or houses.push_out(to, TOUCH) != to:
		return
	for b: int in g.neighbors[a]:
		if not is_wide(g, a, b) or walks.roads.over(to, g.nodes[b], g.heights[a]) > 0.0:
			return
	g.nodes[a] = to


## Whether people stepping aside between [param a] and [param b] touch no house.
static func _free(g: SidewalkGraph, houses: FootprintGrid, a: int, b: int) -> bool:
	var from := g.nodes[a]
	var to := g.nodes[b]
	var side := (to - from).normalized().orthogonal() * TOUCH
	return not houses.overlaps(PackedVector2Array([from + side, to + side, to - side, from - side]))


## Leads link a-b around the house, with new nodes only where the line leaves its old course.
static func _around(walks: GraphSidewalks, houses: FootprintGrid, a: int, b: int) -> void:
	var g := walks.graph
	var from := g.nodes[a]
	var to := g.nodes[b]
	var y := (g.heights[a] + g.heights[b]) * 0.5
	var n := maxi(2, ceili(from.distance_to(to) / STEP))
	var pts := PackedVector2Array()
	for j: int in n + 1:
		var at := from.lerp(to, float(j) / n)
		if houses.blocks(Vector3(at.x, y, at.y)):
			return
		pts.append(at if j == 0 or j == n else houses.push_out(at, GAP))
		if j > 0 and walks.roads.over(pts[j - 1], pts[j], y) > 0.0:
			return
		if houses.push_out(pts[j], TOUCH) != pts[j]:
			return
	g.unlink(a, b)
	var last := a
	for j: int in range(1, n):
		var moved := false
		for k: int in [j - 1, j, j + 1]:
			moved = moved or pts[k] != from.lerp(to, float(k) / n)
		if moved:
			var h := lerpf(g.heights[a], g.heights[b], float(j) / n)
			var id := g.add_node(pts[j], h, minf(g.room[a], g.room[b]))
			g.connect_nodes(last, id)
			last = id
	g.connect_nodes(last, b)
