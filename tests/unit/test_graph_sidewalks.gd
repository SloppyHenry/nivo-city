extends "res://tests/test_case.gd"
## E4 S3.5: Gehweg-Graph der neuen Stadt, Zebras als Überwege.


func _walks() -> GraphSidewalks:
	var graph := TestRealCity.graph()
	return GraphSidewalks.build(graph, GraphTrafficLayout.build(graph, TestRealCity.plan()))


## Genug Knoten, jeder hat Nachbarn; Überwege queren die Fahrbahn.
func test_nodes_and_crossings() -> void:
	var w := _walks()
	assert_true(w.graph.nodes.size() > 1000, "Zu wenige Gehwegknoten")
	assert_true(w.crosswalks.size() > 100, "Zu wenige Überwege")
	for i: int in w.graph.nodes.size():
		assert_false((w.graph.neighbors[i] as Array).is_empty(), "Knoten %d isoliert" % i)
	for k: int in w.crosswalks.size():
		var cw := w.crosswalks[k]
		assert_true(cw.area.size.length() > 6.0, "Überweg %d zu kurz" % k)


## Der größte zusammenhängende Teil umfasst mehr als die Hälfte der Knoten.
func test_mostly_connected() -> void:
	var w := _walks()
	var seen := PackedByteArray()
	seen.resize(w.graph.nodes.size())
	var best := 0
	for start: int in w.graph.nodes.size():
		if seen[start] == 1:
			continue
		var size := 0
		var stack: Array[int] = [start]
		seen[start] = 1
		while not stack.is_empty():
			var n: int = stack.pop_back()
			size += 1
			for m: int in w.graph.neighbors[n]:
				if seen[m] == 0:
					seen[m] = 1
					stack.append(m)
		best = maxi(best, size)
	assert_true(best > w.graph.nodes.size() / 2, "Größter Teil nur %d" % best)


## Autos kennen die Überwege an ihren Ampelspuren.
func test_lanes_know_crosswalks() -> void:
	var graph := TestRealCity.graph()
	var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
	var w := GraphSidewalks.build(graph, layout)
	var net := LaneNet.build(graph, TestRealCity.plan(), layout, w.crossings)
	var with_cw := 0
	for i: int in net.lane_indices():
		with_cw += 1 if net.pieces[i].cw_in >= 0 else 0
	assert_true(with_cw > 100, "Nur %d Spuren mit Überweg" % with_cw)
