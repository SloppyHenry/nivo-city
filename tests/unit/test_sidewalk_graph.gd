extends "res://tests/test_case.gd"
## Tests für SidewalkGraph.

const MIN_CROSSING_EDGE := 9.0
const MAX_CROSSING_EDGE := 13.0
const DRAW_COUNT := 50
const DRAW_SEED := 1
const TOLERANCE := 1.0
const MIN_NEIGHBORS := 2
const PICK_MIN_NEIGHBORS := 3
const VISIT_FACTOR := 2


## Netzwerk und Graph aus der Standard-Stadt-Konfiguration.
## Rückgabe: [Straßennetz, Gehweg-Graph].
func _pair() -> Array:
	var net := RoadNetwork.build(CityConfig.new())
	var graph := SidewalkGraph.build(net)
	return [net, graph]


## Alle Kanten, die auf einem Überweg liegen, mit ihren Knoten und dem
## Überweg-Index.
func _crossing_edges(graph: SidewalkGraph) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for a: int in graph.nodes.size():
		for b: int in graph.neighbors[a]:
			var k: int = graph.crossing_between(a, b)
			if b > a and k >= 0:
				result.append({"a": a, "b": b, "k": k})
	return result


## Anzahl der Überwege, bei denen beide Zielkoten gefunden wurden.
func _expected_crossings(net: RoadNetwork, graph: SidewalkGraph) -> int:
	var count := 0
	for k: int in net.crosswalks.size():
		var cw := net.crosswalks[k]
		var c := cw.get_center()
		var a := -1
		var b := -1
		if net.crosswalk_axes[k] == RoadNetwork.Axis.NS:
			var reach := cw.size.x * 0.5 + net.config.sidewalk_width * 0.5
			a = graph.nearest_node(c + Vector2(-reach, 0.0))
			b = graph.nearest_node(c + Vector2(reach, 0.0))
		else:
			var reach := cw.size.y * 0.5 + net.config.sidewalk_width * 0.5
			a = graph.nearest_node(c + Vector2(0.0, -reach))
			b = graph.nearest_node(c + Vector2(0.0, reach))
		if a != b:
			count += 1
	return count


## Je Platte entstehen vier eigene Eckkoten auf der Mittellinie.
func test_four_nodes_per_slab() -> void:
	var pair := _pair()
	var net := pair[0] as RoadNetwork
	var graph := pair[1] as SidewalkGraph
	assert_eq(graph.nodes.size(), 4 * net.sidewalk_slabs.size(), "Vier Knoten je Platte.")


## Jeder Knoten hat mindestens zwei Nachbarn: zwei Ring- und ein Überweg.
func test_every_node_has_neighbors() -> void:
	var pair := _pair()
	var graph := pair[1] as SidewalkGraph
	for i: int in graph.nodes.size():
		assert_true(
			graph.neighbors[i].size() >= MIN_NEIGHBORS, "Knoten %d hat zu wenig Nachbarn." % i
		)


## Kanten werden beidseitig gespeichert.
func test_symmetric() -> void:
	var pair := _pair()
	var graph := pair[1] as SidewalkGraph
	for a: int in graph.nodes.size():
		for b: int in graph.neighbors[a]:
			assert_true(graph.neighbors[b].has(a), "Kante %d-%d fehlt rückwärts." % [a, b])


## Die Überweg-Kanten entsprechen den gefundenen Überwegen und sind
## zwischen 9 und 13 Meter lang.
func test_crossing_count() -> void:
	var pair := _pair()
	var net := pair[0] as RoadNetwork
	var graph := pair[1] as SidewalkGraph
	var edges := _crossing_edges(graph)
	assert_eq(edges.size(), _expected_crossings(net, graph), "Überweg-Kanten gezählt.")
	assert_true(edges.size() >= int(net.crosswalks.size() / 2), "mindestens halbe Überwege.")
	for edge: Dictionary in edges:
		var length: float = graph.edge_length(edge["a"] as int, edge["b"] as int)
		assert_true(length >= MIN_CROSSING_EDGE, "Kante zu kurz: %.2f." % length)
		assert_true(length <= MAX_CROSSING_EDGE, "Kante zu lang: %.2f." % length)


## Der Mittelpunkt einer Überweg-Kante liegt im Überweg (+ Toleranz).
func test_crossing_edges_match_crosswalks() -> void:
	var pair := _pair()
	var net := pair[0] as RoadNetwork
	var graph := pair[1] as SidewalkGraph
	var edges := _crossing_edges(graph)
	assert_true(edges.size() > 0, "mindestens eine Überweg-Kante.")
	for edge: Dictionary in edges:
		var a := edge["a"] as int
		var b := edge["b"] as int
		var k := edge["k"] as int
		var mid := (graph.nodes[a] + graph.nodes[b]) * 0.5
		var box := net.crosswalks[k].grow(TOLERANCE)
		var msg := "Mittelpunkt (%.2f, %.2f) außerhalb Überweg %d." % [mid.x, mid.y, k]
		assert_true(box.has_point(mid), msg)


## Bei Knoten mit mindestens drei Nachbarn wird der vorherige Knoten nie
## gewählt.
func test_pick_next_avoids_previous() -> void:
	var pair := _pair()
	var graph := pair[1] as SidewalkGraph
	var rng := RandomNumberGenerator.new()
	rng.seed = DRAW_SEED
	for current: int in graph.nodes.size():
		var nb := graph.neighbors[current] as Array[int]
		if nb.size() < PICK_MIN_NEIGHBORS:
			continue
		for draw: int in DRAW_COUNT:
			var previous := nb[0]
			var next := graph.pick_next(current, previous, rng)
			assert_true(next != previous, "Knoten %d: previous %d gewählt." % [current, previous])


## Breitensuche ab Knoten 0 erreicht mehr als die Hälfte aller Knoten.
func test_connected() -> void:
	var pair := _pair()
	var graph := pair[1] as SidewalkGraph
	var seen := [0] as Array[int]
	var queue := [0] as Array[int]
	var visited := 0
	while queue.size() > 0:
		var current: int = queue.pop_back()
		visited += 1
		for n: int in graph.neighbors[current]:
			if not seen.has(n):
				seen.append(n)
				queue.append(n)
	assert_true(visited > int(graph.nodes.size() / VISIT_FACTOR), "erreichte Knoten: %d." % visited)


## Netz und Graph auf der großen Karte mit Zonenkarte.
## Rückgabe: [Straßennetz, Gehweg-Graph].
func _zoned_pair() -> Array:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var net := RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))
	return [net, SidewalkGraph.build(net)]


## Auf der Zone-Karte gibt es Knoten nur auf den Gehwegen der Siedlungsgebiete.
func test_nodes_only_in_settlement() -> void:
	var pair := _zoned_pair()
	var net := pair[0] as RoadNetwork
	var graph := pair[1] as SidewalkGraph
	assert_true(net.zones.cells_of_zone(ZoneMap.Zone.SUBURB).size() > 0, "Die Karte hat Vorstadt.")
	assert_eq(graph.nodes.size(), 4 * net.sidewalk_slabs.size(), "Vier Knoten je Platte.")
	for node: Vector2 in graph.nodes:
		assert_true(net.settlement_at(node), "Knoten auf dem Land.")


## Auf dem Land gibt es keine Überweg-Kanten: dort fehlt der Gehweg.
func test_no_crossings_on_country_roads() -> void:
	var pair := _zoned_pair()
	var net := pair[0] as RoadNetwork
	var graph := pair[1] as SidewalkGraph
	var edges := _crossing_edges(graph)
	assert_true(edges.size() > 0, "mindestens eine Überweg-Kante.")
	for edge: Dictionary in edges:
		var a := edge["a"] as int
		var b := edge["b"] as int
		assert_true(net.settlement_at(graph.nodes[a]), "Knoten a auf dem Land.")
		assert_true(net.settlement_at(graph.nodes[b]), "Knoten b auf dem Land.")
		assert_true(graph.edge_length(a, b) <= MAX_CROSSING_EDGE, "Kante zu lang.")

## Zusammenfassung: Der Gehweg-Graph bildet die Überweg-Geometrie korrekt
## ab und verbindet die Gehweg-Knoten der inneren Platten.
