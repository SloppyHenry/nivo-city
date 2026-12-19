class_name P2Rules
extends RefCounted
## Rules part of the bridge and tunnel run: a street over the river too short for its ramps
## is refused with a reason, and the bridge piers stand at the same places in partial
## windows as in the full build.

var r: Object


func _init(run: Object) -> void:
	r = run


func run_all() -> void:
	await short_over_water()
	piers_agree()


## 70 m across the river (needs ≈ 40 m ramps per side): invalid with the reason.
func short_over_water() -> void:
	var tool: RoadTool = r.roads.tool
	await r.bar_button("Auto")
	tool.lift.offset = 0.0
	tool.lift.start_offset = 0.0
	tool.motion(Vector2(P2Map.RIVER_X - 35, 200), false, 300.0, Vector2(640, 400))
	tool.press()
	tool.motion(Vector2(P2Map.RIVER_X + 35, 200), false, 300.0, Vector2(640, 400))
	await r.frames(2)
	var text: String = tool.label.text
	r.check(
		"Zu kurz über Wasser: ungültig",
		not bool(tool.current.get("valid", true)),
		text.replace("\n", " | ")
	)
	r.check(
		"Zu kurz über Wasser: Grund im Label",
		text.contains("zu kurz für Brücke über Wasser"),
		text.replace("\n", " | ")
	)
	await r.shot("zu_kurz_ueber_wasser")
	tool.cancel()


## Piers of the overpass: the full graph and two half windows place the same piers.
func piers_agree() -> void:
	var plan: StreetPlanData = r.roads.editor.plan
	var ground: GroundHeight = r.terrain.field
	var full := _logged(StreetGraph.build(plan), ground, plan.kind_index)
	var parts: Array = []
	for rect: Rect2 in [Rect2(-260, 0, 260, 100), Rect2(0, 0, 260, 100)]:
		var sub := RoadSubPlan.make(plan, rect, RoadRebuild.RIM)
		parts.append_array(_logged(StreetGraph.build(sub), ground, plan.kind_index))
	var near_over := full.filter(
		func(i: int) -> bool:
			var q: Vector3 = plan.kind_index.piers[i][0]
			return absf(q.z - 50.0) < 5.0
	)
	var missing := near_over.filter(func(i: int) -> bool: return not parts.has(i))
	r.check(
		"Pfeiler: Teilfenster wie Vollaufbau",
		not near_over.is_empty() and missing.is_empty(),
		"%d Pfeiler, %d fehlen" % [near_over.size(), missing.size()]
	)
	print(
		(
			"P2 MESSUNG pfeiler_gesamt=%d ueberfuehrung=%d"
			% [plan.kind_index.piers.size(), near_over.size()]
		)
	)


static func _logged(g: StreetGraph, ground: GroundHeight, kinds: StreetKindIndex) -> Array:
	BridgeMesher.pier_log = []
	BridgeMesher.build(g, ground, kinds)
	var out: Array = BridgeMesher.pier_log
	BridgeMesher.pier_log = null
	return out
