class_name StreetSpans
extends RefCounted
## Nutzbare Abschnitte der Kanten zwischen den Kreuzungsflächen (E4 S3.1):
## Arc-Length [s0, s1] je Kante, Abzüge aus [StreetJunction]. Dazu Punkt- und
## Seitenhilfen für alles, was am Straßenrand steht (Laternen, Ampeln, Möbel).


## Ein Abschnitt: Kante [edge] von [s0] bis [s1] (Arc-Length ab [member StreetGraph.Edge.a]).
class Span:
	extends RefCounted
	var edge: int = -1
	var s0: float = 0.0
	var s1: float = 0.0


## Alle nicht absorbierten Kanten mit ihrem Abschnitt zwischen den Knotenflächen.
static func all(graph: StreetGraph) -> Array[Span]:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var out: Array[Span] = []
	for i: int in graph.edges.size():
		if gone.has(i):
			continue
		var e := graph.edges[i]
		var sp := Span.new()
		sp.edge = i
		sp.s0 = jd.get(e.a, {}).get("pull", {}).get(i, 0.0)
		sp.s1 = StreetMesher.path_length(e.points) - jd.get(e.b, {}).get("pull", {}).get(i, 0.0)
		out.append(sp)
	return out


## Abzug der Kante [i] am Knoten [n] (0 ohne Knotenfläche).
static func pull(graph: StreetGraph, n: int, i: int) -> float:
	var jd := StreetJunction.junction_data(graph)
	return jd.get(n, {}).get("pull", {}).get(i, 0.0)


## Punkt bei [s] mit Querversatz [lateral] (positiv = links der Richtung a→b):
## [Vector3 Lage, Vector3 Tangente a→b, Vector3 links].
static func frame_at(e: StreetGraph.Edge, s: float, lateral: float) -> Array:
	var pa: Array = StreetMesher.point_at(e.points, s)
	var p: Vector3 = pa[0]
	var d: Vector2 = pa[1]
	var left := Vector3(d.y, 0.0, -d.x)
	return [p + left * lateral, Vector3(d.x, 0.0, d.y), left]


## Arc-Length [d] vom Knoten [n] aus gemessen, umgerechnet auf die Kante.
static func s_from(e: StreetGraph.Edge, n: int, d: float) -> float:
	return d if n == e.a else StreetMesher.path_length(e.points) - d
