class_name BlockRing
extends RefCounted
## Outline of a block along the middle of its streets ([member BlockFinder.Block.ring]): with
## the bends of curved streets, without the dead ends inside. The ground between the streets
## fills it completely; the streets lie on top.


## Ring of face [param face] of [param graph] ([method BlockFinder._faces]); empty if nothing
## closed is left (a network without a loop).
static func of(graph: StreetGraph, face: Dictionary) -> PackedVector2Array:
	var nodes: Array = face["nodes"]
	var edges: Array = face["edges"]
	var seen := {}
	for e: int in edges:
		seen[e] = int(seen.get(e, 0)) + 1
	var best := PackedVector2Array()
	var best_area := 0.0
	var line := PackedVector2Array()
	var trail: Array[int] = []  # nodes of the open line
	var marks: Array[int] = []  # where each of them starts in it
	for i: int in edges.size():
		if int(seen[edges[i]]) > 1:
			continue  # dead end or link: walked there and back
		var n: int = nodes[i]
		var at := trail.find(n)
		if at >= 0:  # back at a node: a closed loop
			var loop := line.slice(marks[at])
			var a := absf(BlockFinder._shoelace(loop))
			if a > best_area:
				best_area = a
				best = loop
			line.resize(marks[at])
			trail.resize(at)
			marks.resize(at)
		trail.append(n)
		marks.append(line.size())
		line.append_array(_points(graph.edges[edges[i]], n))
	if absf(BlockFinder._shoelace(line)) > best_area:
		best = line
	return best if best.size() >= 3 else PackedVector2Array()


## Points of [param e] walked from node [param from], without the last one.
static func _points(e: StreetGraph.Edge, from: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in e.points:
		out.append(Vector2(p.x, p.z))
	if e.a != from:
		out.reverse()
	out.resize(out.size() - 1)
	return out
