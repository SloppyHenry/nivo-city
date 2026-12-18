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
	var t := Time.get_ticks_usec()
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	var plazas := StreetPlazas.build(graph, plan)
	var res := StreetSeamCheck.run(graph, meshes, [plazas.paved])
	print("P7 NEONTAL ZEIT %s graph_flaechen_ms=%.0f kanten=%d" % [tag, ms, graph.edges.size()])
	print("P7 NEONTAL %s %s" % [tag, StreetSeamCheck.line(res)])
	for n: String in StreetSeamCheck.NAMES:
		var row: Array = res[n]
		print("P7 NEONTAL ORT %s %s %.3f bei %s" % [tag, n, row[0], row[2]])
	var cam: Node = bm.get("cam")
	_day()
	for k: int in PLACES.size():
		cam.call("jump_to", PLACES[k], 45.0)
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
