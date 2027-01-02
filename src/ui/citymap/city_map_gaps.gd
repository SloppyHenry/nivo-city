class_name CityMapGaps
extends RefCounted
## Streets of the plan that the game does not build: grid streets end at the rim of a Broadway
## square, and short rests between such a square and the next junction are left out
## ([method StreetPlazaEnds.prune_stubs]). Houses stand there, so no map may draw a street.

## A street is built where the network runs at most this far (m) beside its line ...
const NEAR := 1.0
## ... measured this far (m) from the rim of the square.
const INWARD := 3.0

var _plan: StreetPlanData
## null: the plan has no such squares, every street is built as drawn.
var _graph: StreetGraph = null


## [param graph]: the network of [param plan]; built here if it is missing but needed.
func _init(plan: StreetPlanData, graph: StreetGraph = null) -> void:
	_plan = plan
	if plan.plazas.any(func(p: StreetPlanData.Plaza) -> bool: return p.kind == "bw"):
		_graph = graph if graph != null else StreetGraph.build(plan)


## The parts of [param line], a street of class [param cls], that are really there.
func built(line: PackedVector2Array, cls: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if _graph == null or cls != StreetGraph.Class.GRID:
		out.append(line)
		return out
	var points: Array[Vector3] = []
	for p: Vector2 in line:
		points.append(Vector3(p.x, 0.0, p.y))
	for piece: Dictionary in StreetPlazas.clip_roads([{"cls": cls, "points": points}], _plan):
		var rims := StreetPlazas.rim_points([piece], _plan)
		var left := CityMapData.flat(piece["points"] as Array[Vector3])
		for _end: int in 2:
			if left.size() >= 2 and rims.has(left[0]):
				left = _from_network(left)
			left.reverse()
		if left.size() >= 2:
			out.append(left)
	return out


## [param line] from where the network begins; its start lies at the rim of a square.
func _from_network(line: PackedVector2Array) -> PackedVector2Array:
	var probe := line[0].move_toward(line[1], INWARD)
	for e: StreetGraph.Edge in _graph.edges:
		if StreetGraph.polyline_distance(probe, e.points) <= NEAR:
			return line
	for i: int in line.size() - 1:
		var first := INF
		for n: Vector3 in _graph.nodes:
			var at := Vector2(n.x, n.z)
			var foot := Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])
			if foot.distance_to(at) <= NEAR:
				first = minf(first, line[i].distance_to(foot))
		if first < INF:
			var rest := PackedVector2Array([line[i].move_toward(line[i + 1], first)])
			rest.append_array(line.slice(i + 1))
			return rest
	return PackedVector2Array()
