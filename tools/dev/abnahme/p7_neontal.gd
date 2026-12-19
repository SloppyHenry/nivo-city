extends RefCounted
## Street engine run on Neontal (started by `p7_strassen_engine.gd -- <tag> neontal`):
## the editor's street plan, rebuilt and measured ([StreetSeamCheck]), pictures of fixed
## places. Output "P7 NEONTAL …".

## Fixed places for before/after pictures (x, z): where the run before the rebuild found
## the largest gap, sidewalk hole, width swing and kink.
const PLACES: Array[Vector2] = [
	Vector2(-12.6, 281.5), Vector2(-292.8, -60.9), Vector2(450.6, -5.5), Vector2(762.0, 1139.1)
]

var tree: SceneTree


func run(scene_tree: SceneTree, tag: String) -> int:
	tree = scene_tree
	var bm: Node = tree.current_scene.get_node("BuildMode")
	var roads: BuildRoads = bm.get("roads")
	while not roads.store.is_ready():
		await tree.process_frame
	var plan: StreetPlanData = roads.editor.plan
	P7PlanDump.save(plan)
	var t := Time.get_ticks_usec()
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	var plazas := StreetPlazas.build(graph, plan)
	var res := StreetSeamCheck.run(graph, meshes, [plazas.paved])
	print("P7 NEONTAL ZEIT %s graph_flaechen_ms=%.0f kanten=%d" % [tag, ms, graph.edges.size()])
	print("P7 NEONTAL %s %s" % [tag, StreetSeamCheck.line(res)])
	_missing_mouths(graph)
	var shown := _editor_surfaces(roads.store)
	var res_ed := StreetSeamCheck.run(graph, shown, [plazas.paved])
	print("P7 NEONTAL EDITOR %s %s" % [tag, StreetSeamCheck.line(res_ed)])
	for n: String in StreetSeamCheck.NAMES:
		for spot: Vector3 in res_ed[n][3]:
			print(
				(
					"P7 NEONTAL EDITORSTELLE %s %s %.3f bei (%.1f, %.1f)"
					% [tag, n, spot.y, spot.x, spot.z]
				)
			)
	for n: String in StreetSeamCheck.NAMES:
		var row: Array = res[n]
		print("P7 NEONTAL ORT %s %s %.3f bei %s" % [tag, n, row[0], row[2]])
		for spot: Vector3 in row[3]:
			print(
				"P7 NEONTAL STELLE %s %s %.3f bei (%.1f, %.1f)" % [tag, n, spot.y, spot.x, spot.z]
			)
	var cam: Node = bm.get("cam")
	_day()
	var places := PLACES.duplicate()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("@"):
			var xz := a.substr(1).split(",")
			places.append(Vector2(float(xz[0]), float(xz[1])))
	for k: int in places.size():
		cam.call("jump_to", places[k], 45.0)
		await _shot("%s_neontal_%d" % [tag, k], Vector2i(1600, 1000))
	cam.call("jump_to", PLACES[0], 45.0)
	await _shot("%s_neontal_deck" % tag, Vector2i(1280, 800))
	return 0 if StreetSeamCheck.clean(res) else 1


## Work light on (key T in the editor).
func _day() -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_T
		ev.physical_keycode = KEY_T
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await tree.process_frame


func _shot(name: String, size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	tree.root.size = size
	for i: int in 30:
		await tree.process_frame
	DirAccess.make_dir_recursive_absolute(P7Szene.SHOTS)
	tree.root.get_texture().get_image().save_png("%s/p7_%s.png" % [P7Szene.SHOTS, name])


## Arm ends whose cross-section is not on the junction outline (seams there).
static func _missing_mouths(graph: StreetGraph) -> void:
	var was := StreetSweep.begin(graph, StreetSweep.wanted())  # junctions as the mesh sees them
	var jd := StreetJunction.junction_data(graph)
	var miss := 0
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		var ring := PackedVector2Array()
		for poly: PackedVector2Array in cl.asphalt:
			ring.append_array(poly)
		for m: StreetJunctionMesh.Mouth in StreetJunctionMesh.mouths_of(graph, cl, jd):
			for q: Vector2 in [m.a, m.b]:
				var best := INF
				for p: Vector2 in ring:
					best = minf(best, p.distance_to(q))
				if best > StreetJunctionMesh.SNAP:
					miss += 1
					if miss <= 12:
						print(
							(
								"P7 NEONTAL MUENDUNG fehlt %s abstand %.3f knoten %s"
								% [q, best, cl.nodes]
							)
						)
	print("P7 NEONTAL MUENDUNGEN fehlend=%d" % miss)
	StreetSweep.finish(graph, was)


## Surfaces as the editor shows them: the cells of the road store, merged per label.
static func _editor_surfaces(store: RoadStore) -> StreetMesher.MeshSet:
	var out := StreetMesher.MeshSet.new()
	for c: Vector2i in store.cells:
		var cell: Dictionary = store.cells[c]
		for pair: Array in [
			["Asphalt", out.asphalt], ["Kantstein", out.curb], ["Gehweg", out.sidewalk]
		]:
			if cell.has(pair[0]):
				StreetMesher._append(pair[1], cell[pair[0]])
	return out
