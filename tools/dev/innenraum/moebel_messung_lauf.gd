extends Node
## Sequence for [code]moebel_messung.gd[/code].

const SHOTS := "res://.tmp/shots/moebelliste/"
const FOLDER := "res://.tmp/haeuser/"
const EYE := 1.6
const RADIUS := 25.0
const FRAMES := 150
const ENTRY := {"art": "dienst", "ganz": false, "tueren": []}

var _cam := Camera3D.new()
var _sizes: Dictionary[String, int] = {}
## Points of view [eye, target] of the house, chosen while it is empty.
var _views: Array = []


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	add_child(NightEnvironment.new())
	_cam.fov = 70.0
	add_child(_cam)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var args := OS.get_cmdline_user_args()
	var folder := args[1] if args.size() > 1 and args[1] != "ohne-einzeln" else FOLDER
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".glb"):
			await _house(folder.path_join(file), not "ohne-einzeln" in args)
	await _hall()


func _house(file: String, singles: bool) -> void:
	var part := file.get_file().get_basename()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(file, state)
	var node := doc.generate_scene(state)
	_own(node, node)
	var scene := PackedScene.new()
	scene.pack(node)
	node.free()
	var m := InteriorModel.from_scene("probe/" + part, scene, _entry(part))
	var groups: Array[Dictionary] = m.pieces
	var level := _fullest(groups)
	var index := 0 if m.floors == 1 else maxi(level, 0)
	var data := m.floor_data(index, true)
	var spot := _densest(groups, level)
	print("MESSUNG %s: %s" % [part, _numbers(groups, level, spot)])
	for mode: String in ["leer", "liste", "einzeln"] if singles else ["leer", "liste"]:
		await _mode(m, data, mode, spot, part)


## An open floor with more and more pieces within [constant RADIUS]: what a room may hold.
func _hall() -> void:
	var parts := PackedStringArray()
	for part: String in PieceSources.all():
		if InteriorPiece.exists(part):
			parts.append(part)
	_cam.look_at_from_position(Vector3(0.0, EYE, RADIUS * 0.6), Vector3(0.0, 0.4, 0.0))
	for count: int in [0, 500, 1000, 2000, 4000]:
		var groups := {}
		var step := RADIUS * 1.77 / sqrt(maxf(count, 1.0))
		var side := int(sqrt(count))
		for i: int in side * side:
			var at := [(i % side - side * 0.5) * step, floorf(float(i) / side - side * 0.5) * step]
			var place := [0, 0, at[0], at[1], 0.0, (i * 37) % 360]
			HouseList._sort_in(groups, parts[(i * 7) % mini(parts.size(), 120)], place, 0)
		var list: Array = groups.values()
		for g: Dictionary in list:
			g["mid"] = (g["xfs"][0] as Transform3D).origin
		var node := Node3D.new()
		add_child(node)
		var hung := HouseFurniture.hang(list, node)
		await _wait(0.5)
		while hung != null and not hung.is_ready_here():
			await get_tree().process_frame
		await _wait(1.0)
		var tris := hung.triangles if hung != null else 0
		print("MESSUNG Halle %d Möbel, %d Dreiecke: %s" % [side * side, tris, await _frames()])
		await _shot("halle_%d" % count)
		node.queue_free()


func _mode(m: InteriorModel, data: Dictionary, mode: String, spot: Vector3, part: String) -> void:
	var shown := data.duplicate()
	if mode != "liste":
		shown["einrichtung"] = [] as Array[Dictionary]
	_views = [] if mode == "leer" else _views
	_look(spot, 0)
	var room := InteriorRoom.new(false)
	add_child(room)
	room.show_floor(m, shown)
	room.show_shell(true)
	if mode == "einzeln":
		_singles(data["einrichtung"], room)
	if _views.is_empty():
		await _find_views(m, data["einrichtung"], room)
	var worst := 0.0
	var began := Time.get_ticks_msec()
	var hung := room.find_child("Moebel", true, false) as HouseFurniture
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - began < 6000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		if hung != null and hung.is_ready_here():
			break
	var ready_ms := Time.get_ticks_msec() - began
	await _wait(1.0)
	for turn: int in 4:
		_look(spot, turn)
		await _wait(0.4)
		var got := await _frames()
		print("MESSUNG   %s Blick %d: %s" % [mode, turn, got])
		if mode != "einzeln":
			await _shot("%s_%d_%s" % [part, turn, mode])
	if hung != null:
		print("MESSUNG   Aufbau %d ms, längstes Bild %.1f ms" % [ready_ms, worst])
	room.queue_free()
	await _wait(0.5)


func _frames() -> String:
	var ms := PackedFloat32Array()
	var gpu := 0.0
	var cpu := 0.0
	var view := get_viewport().get_viewport_rid()
	var last := Time.get_ticks_usec()
	for i: int in FRAMES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ms.append(float(now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)
	ms.sort()
	return (
		"Bild %.2f ms (p95 %.2f), GPU %.2f, CPU %.2f, %d Aufrufe, %d Dreiecke"
		% [
			ms[FRAMES / 2],
			ms[int(FRAMES * 0.95)],
			gpu / FRAMES,
			cpu / FRAMES,
			RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
			),
			RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
			)
		]
	)


## One node per piece, as shops and pubs do it ([InteriorFurniture]).
func _singles(groups: Array, room: Node3D) -> void:
	var sources := PieceSources.all()
	for g: Dictionary in groups:
		if not sources.has(g["teil"]):
			continue
		var scene := load(str(sources[g["teil"]])) as PackedScene
		for xf: Transform3D in g["xfs"]:
			var node := scene.instantiate() as Node3D
			for far: Node in node.find_children("*_fern", "", true, false):
				far.free()
			InteriorLook.tune_node(node)
			node.transform = xf * node.transform
			room.add_child(node)


func _numbers(groups: Array[Dictionary], level: int, spot: Vector3) -> String:
	var all := Vector2i.ZERO
	var near := Vector2i.ZERO
	var missing := {}
	for g: Dictionary in groups:
		if int(g["e"]) != level:
			continue
		var part := str(g["teil"])
		if not InteriorPiece.exists(part):
			missing[part] = true
			continue
		if not _sizes.has(part):
			_sizes[part] = (load(InteriorPiece.path(part)) as InteriorPiece).triangles
		for xf: Transform3D in g["xfs"]:
			all += Vector2i(1, _sizes[part])
			if xf.origin.distance_to(spot) <= RADIUS:
				near += Vector2i(1, _sizes[part])
	return (
		"Etage %d: %d Möbel, %d Dreiecke; im Umkreis %d m: %d, %d; fehlt: %s"
		% [level, all.x, all.y, int(RADIUS), near.x, near.y, ", ".join(missing.keys())]
	)


static func _entry(part: String) -> Dictionary:
	var all := InteriorCatalog.load_file()
	for key: String in all.keys():
		if key.get_file() == part:
			return all.entry(key)
	return ENTRY


static func _fullest(groups: Array[Dictionary]) -> int:
	var count: Dictionary[int, int] = {}
	for g: Dictionary in groups:
		var e := int(g["e"])
		count[e] = count.get(e, 0) + (g["xfs"] as Array).size()
	var best := 0
	for e: int in count:
		best = e if count[e] > count.get(best, 0) else best
	return best


## Place on floor [param level] with the most pieces around it.
static func _densest(groups: Array[Dictionary], level: int) -> Vector3:
	var best := Vector3.ZERO
	var most := -1
	for g: Dictionary in groups:
		if int(g["e"]) != level:
			continue
		var n := 0
		for other: Dictionary in groups:
			if int(other["e"]) == level and g["mid"].distance_to(other["mid"]) < 12.0:
				n += (other["xfs"] as Array).size()
		if n > most:
			most = n
			best = g["mid"]
	return best


## The four widest views over the furniture of this floor.
func _find_views(m: InteriorModel, groups: Array, room: Node3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := room.get_world_3d().direct_space_state
	var found: Array = []
	for g: Dictionary in groups:
		var eye: Vector3 = g["mid"]
		eye.y = m.floor_y(int(g["e"])) + 0.25 + EYE
		for k: int in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0)
			var hit := space.intersect_ray(
				PhysicsRayQueryParameters3D.create(eye, eye + dir * 14.0)
			)
			var free: float = eye.distance_to(hit["position"]) if not hit.is_empty() else 0.0
			var there := 0
			for other: Dictionary in groups:
				var way: Vector3 = other["mid"] - eye
				if way.length() < free and way.normalized().dot(dir) > 0.75:
					there += (other["xfs"] as Array).size()
			found.append([there, eye, eye + dir * 4.0 + Vector3.DOWN * 0.8])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for f: Array in found:
		if _views.all(func(v: Array) -> bool: return v[0].distance_to(f[1]) > 4.0):
			_views.append([f[1], f[2]])


func _look(spot: Vector3, turn: int) -> void:
	if turn < _views.size():
		_cam.look_at_from_position(_views[turn][0], _views[turn][1])
		_cam.make_current()
		return
	var dir := Vector3.FORWARD.rotated(Vector3.UP, turn * PI * 0.5)
	var eye := spot - dir * 3.0 + Vector3.UP * EYE
	_cam.look_at_from_position(eye, spot + dir * 4.0 + Vector3.UP * 0.6)
	_cam.make_current()


static func _own(node: Node, root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = root
		_own(child, root)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
