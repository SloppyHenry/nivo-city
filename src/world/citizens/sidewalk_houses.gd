class_name SidewalkHouses
extends RefCounted
## Sidewalks past a house that stands out onto them: the crowd knows no walls, so the walking
## line keeps far enough off the house for people who step aside. Nothing changes where no
## house is near the line.

## Side step of the crowd (`MAX_SIDE`) plus half a body (`BODY_HALF`) and a little air (m).
const GAP := 1.3
## Distance (m) between the points of a line led around a house.
const STEP := 1.0


static func clear(walks: GraphSidewalks, houses: FootprintGrid) -> void:
	var g := walks.graph
	for a: int in g.nodes.size():
		for b: int in (g.neighbors[a] as Array[int]).duplicate():
			var narrow := minf(g.room[a], g.room[b]) < GAP
			if b < a or narrow or g.crossing_between(a, b) >= 0:
				continue
			if houses.overlaps(_strip(g.nodes[a], g.nodes[b])):
				_around(walks, houses, a, b)


## The line from [param a] to [param b] with [constant GAP] m on each side.
static func _strip(a: Vector2, b: Vector2) -> PackedVector2Array:
	var side := (b - a).normalized().orthogonal() * GAP
	return PackedVector2Array([a + side, b + side, b - side, a - side])


## Leads link a-b around the house; it stays as it is if that would need the roadway.
static func _around(walks: GraphSidewalks, houses: FootprintGrid, a: int, b: int) -> void:
	var g := walks.graph
	var from := g.nodes[a]
	var to := g.nodes[b]
	var y := (g.heights[a] + g.heights[b]) * 0.5
	var n := maxi(2, ceili(from.distance_to(to) / STEP))
	var pts := PackedVector2Array()
	for j: int in n + 1:
		pts.append(houses.push_out(from.lerp(to, float(j) / n), GAP))
		if j > 0 and walks.roads.over(pts[j - 1], pts[j], y) > 0.0:
			return
	g.nodes[a] = pts[0]
	g.nodes[b] = pts[n]
	g.unlink(a, b)
	var half := minf(g.room[a], g.room[b])
	var last := a
	for j: int in range(1, n):
		var h := lerpf(g.heights[a], g.heights[b], float(j) / n)
		var id := g.add_node(pts[j], h, half)
		g.connect_nodes(last, id)
		last = id
	g.connect_nodes(last, b)
