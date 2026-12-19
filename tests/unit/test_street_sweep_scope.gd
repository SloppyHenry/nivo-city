extends "res://tests/test_case.gd"
## The swept meshing scope ([StreetSweep.begin]) is a mark on one graph: meshing never
## changes the classic junction data that traffic reads, and a background pass
## ([RoadExact]) builds its own graph instead of marking a shared one.

const PLAN := "res://resources/city/street_plan.json"


func test_meshing_keeps_classic_junctions() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var before := _pulls(graph)
	StreetMesher.build(graph, plan)
	StreetPlazas.build(graph, plan)
	assert_false(StreetSweep.active(graph), "Bereich nach dem Vernetzen geschlossen")
	assert_eq(_pulls(graph), before, "klassische Kreuzungsdaten unverändert")


func test_background_pass_does_not_mark_the_shared_graph() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var before := _pulls(graph)
	var p := RoadExact.Pass.new()
	p.plan = plan
	p.ground = GroundHeight.new()
	p.task = WorkerThreadPool.add_task(RoadExact.run.bind(p))
	var marked := false
	var changed := false
	while not p.done():
		marked = marked or graph.has_meta(StreetSweep.SCOPE)
		changed = changed or _pulls(graph) != before
		OS.delay_msec(5)
	WorkerThreadPool.wait_for_task_completion(p.task)
	assert_false(marked, "gemeinsamer Graph nie im Sweep-Bereich")
	assert_false(changed, "klassische Kreuzungsdaten während des Durchgangs gleich")


## Per node and edge the cutback ("pull") of the classic junction data, rounded to 1 mm.
func _pulls(graph: StreetGraph) -> Dictionary:
	var out := {}
	var jd := StreetJunction.junction_data(graph)
	for n: int in jd:
		var pull: Dictionary = jd[n].get("pull", {})
		for e: int in pull:
			out["%d/%d" % [n, e]] = snappedf(float(pull[e]), 0.001)
	return out
