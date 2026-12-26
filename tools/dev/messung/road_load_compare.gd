@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")
extends SceneTree
## Streets of a map with terrain at loading: one full build ([RoadExact], the game) against
## partial windows first and the full build after them (the map editor's way). Prints times
## per mesher and how many cells differ by more than 1 mm.
## Call: godot --headless --path . --script tools/dev/start.gd -- \
##   res://tools/dev/messung/road_load_compare.gd <map folder>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MapSource.active_dir = OS.get_cmdline_user_args()[1]
	var map := MapSource.map_for(StreetBuilder.PLAN)
	var streets := StreetBuilder.new()
	root.add_child(streets)
	if streets.plan == null:
		streets.build()
	var store := RoadStore.new()
	root.add_child(store)
	store.adopt(streets)
	while not store.is_ready():
		await process_frame
		store.poll()
	var flat := MapPlan.to_plan(map, GroundHeight.new())
	var follow := TerrainFollow.new()
	follow.set_field(TerrainCodec.decode(map.terrain))
	var plan := MapPlan.to_plan(map, follow.field)
	follow.apply(plan)
	_parts(plan, follow.field)
	var direct := _full(store, plan, follow.field)
	var t0 := Time.get_ticks_msec()
	var changed := TerrainQueue.changed_cells(flat, plan)
	RoadRebuild.new().run(store, plan, follow.field, changed)
	print("LOAD windows %d ms, %d cells" % [Time.get_ticks_msec() - t0, changed.size()])
	var twice := _full(store, plan, follow.field)
	var bad := 0
	for c: Vector2i in _union(direct, twice):
		if not RoadCellCompare.same(direct.get(c, {}), twice.get(c, {})):
			bad += 1
	print("LOAD cells %d / %d, different %d" % [direct.size(), twice.size(), bad])
	quit(1 if bad > 0 else 0)


## Cells after a full build on top of [param store].
func _full(store: RoadStore, plan: StreetPlanData, ground: GroundHeight) -> Dictionary:
	var p := RoadExact.Pass.new()
	p.plan = plan
	p.ground = ground
	for c: Vector2i in store.cells:
		p.cells[c] = (store.cells[c] as Dictionary).duplicate()
	RoadExact.run(p)
	print("LOAD full build %d ms, %d cells swapped" % [p.ms, p.diff.size()])
	var out := p.cells.duplicate()
	for c: Vector2i in p.diff:
		out[c] = p.diff[c]
	return out


static func _union(a: Dictionary, b: Dictionary) -> Array:
	var all := a.duplicate()
	all.merge(b)
	return all.keys()


## Time of every mesher of [method RoadSurfaces.build_all].
func _parts(plan: StreetPlanData, ground: GroundHeight) -> void:
	var made := {}
	var jobs := {
		"graph": func(): made["g"] = StreetGraph.build(plan),
		"mesher": func(): made["m"] = StreetMesher.build(made["g"], plan),
		"markings": func(): StreetMarkings.build(made["g"], plan),
		"plazas": func(): StreetPlazas.build(made["g"], plan),
		"paths": func(): PathMesher.build(plan),
		"stairs": func(): StairsMesher.build(plan),
		"bridges": func(): BridgeMesher.build(made["g"], ground, plan.kind_index),
		"tunnels": func(): TunnelMesher.build(plan.kind_index, ground),
		"tracks": func(): TrackMesher.build(plan),
		"split": func(): SurfaceCells.split(made["m"].asphalt, RoadStore.CELL),
	}
	for name: String in jobs:
		var t0 := Time.get_ticks_usec()
		jobs[name].call()
		print("LOAD   %-9s %8.1f ms" % [name, (Time.get_ticks_usec() - t0) / 1000.0])
