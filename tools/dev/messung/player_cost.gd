@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends SceneTree
## What the player's own picture costs at places of a map: the figure stands there with its own
## camera, looks in four directions, then parts of the scene are switched off one after another.
## Window, own HOME, nothing else running:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/player_cost.gd \
##     <map folder or "nivo"> [dir=0..3] [parts] [passes] [drawn] [nodes] [pictures=<prefix>] <place>...
## <place>: street:<x>,<z> | stairs:<x>,<z>,<0 street .. 1 platform> (the nearest entrance) |
## room:<x>,<z>[,<floor>] (inside the nearest building)

const Drawn := preload("res://tools/dev/messung/drawn.gd")
const ScriptCost := preload("res://tools/dev/messung/script_cost.gd")
const MapPick := preload("res://tools/dev/messung/map_pick.gd")
const FRAMES := 40
const SETTLE := 40

var _view: SubViewport
var _scene: Node3D
var _parts_too := false
var _nodes_too := false
var _passes_too := false
var _drawn_too := false
var _pictures := ""
## Directions looked at: all four or the one after `dir=`.
var _dirs: Array = [0, 1, 2, 3]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not MapPick.begin(args[1]):
		quit(1)
		return
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame
	print("COST loaded after %.1f s" % (Time.get_ticks_msec() / 1000.0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_view = current_scene.get_node("PixelViewport/SubViewport")
	RenderingServer.viewport_set_measure_render_time(_view.get_viewport_rid(), true)
	_scene = _view.get_node("Scene3D")
	await create_timer(12.0).timeout
	await _go_out()
	for arg: String in args.slice(2):
		if arg == "parts":
			_parts_too = true
		elif arg == "passes":
			_passes_too = true
		elif arg == "drawn":
			_drawn_too = true
		elif arg == "nodes":
			_nodes_too = true
		elif arg.begins_with("dir="):
			_dirs = [int(arg.trim_prefix("dir="))]
		elif arg.begins_with("pictures="):
			_pictures = arg.trim_prefix("pictures=")
		else:
			await _place(arg)
	root.get_node(^"SceneRouter").call(&"quit_clean")


func _figure() -> AvatarController:
	return current_scene.get_node("PlayerModeSwitch").avatar


func _place(arg: String) -> void:
	var kind := arg.get_slice(":", 0)
	var n := arg.get_slice(":", 1).split_floats(",")
	var at := Vector2(n[0], n[1])
	var a := _figure()
	var ground := _scene.get_node("CityLife").road as RoadHeight
	_allow_jumps()
	var y := ground.height_at(at.x, at.y)  # NAN inside a house: [method _to_room] sets it
	a.position = Vector3(at.x, a.position.y if is_nan(y) else y + 0.1, at.y)
	await create_timer(6.0).timeout
	_allow_jumps()
	if kind == "stairs":
		await _to_stairs(a, at, n[2])
	elif kind == "room":
		await _to_room(a, at, int(n[2]) if n.size() > 2 else 0)
	print("COST == %s figure %s" % [arg, a.position])
	var memory := []
	for m: int in [Performance.RENDER_VIDEO_MEM_USED, Performance.RENDER_TEXTURE_MEM_USED]:
		memory.append(int(Performance.get_monitor(m) / 1048576.0))
	print("COST video memory, textures of it (MB) ", memory, " picture ", _view.size)
	await _measure("all", arg)
	if _drawn_too:
		Drawn.print_top(_scene, _view.get_camera_3d(), 45)
	if _nodes_too:
		await ScriptCost.run(self)
	if _parts_too or _passes_too:
		for part: Array in _passes() + (_parts() if _parts_too else []):
			part[1].call(false)
			await _measure("- " + str(part[0]), "")
			part[1].call(true)
		await _measure("all again", "")


## The server takes the next way of the figure as walked, however far it is.
func _allow_jumps() -> void:
	var host := current_scene.find_child("GameHost", true, false) as GameHost
	for player: PlayerRecord in host.server_core().online():
		player.budget = 1e6


## Onto the stairs: the opening is at the street, the platform about 5 m below, 6 m further on.
func _to_stairs(a: AvatarController, at: Vector2, down: float) -> void:
	var metro := _scene.get_node("UBahn") as MetroWorld
	var best: MetroLayout.Shaft = null
	for s: MetroLayout.Shaft in metro.layout.shafts:
		var d := Vector2(s.xf.origin.x, s.xf.origin.z).distance_to(at)
		if (
			s.used
			and (best == null or d < Vector2(best.xf.origin.x, best.xf.origin.z).distance_to(at))
		):
			best = s
	metro.walk.where = MetroWalk.Where.STATION
	metro.walk._hall = metro.layout.hall(best.station)
	a.position = best.xf * Vector3(0.0, 0.3 - 5.0 * down, -4.2 + 9.0 * down)
	a.yaw = atan2(best.xf.basis.z.x, best.xf.basis.z.z) + PI
	a.camera.yaw = a.yaw
	a.stairs.reset()
	await create_timer(4.0).timeout


## Out of the own apartment, where a new player starts: its window would go on drawing the city
## and keep the full models of the houses around itself.
func _go_out() -> void:
	var home := _indoors().home
	while home.busy:
		await process_frame
	if home.is_inside():
		await home.leave(_figure(), home.entrance_door(_figure().global_position))


func _indoors() -> InteriorGame:
	for g: Node in current_scene.find_children("*", "", true, false):
		if g is InteriorGame:
			return g
	return null


func _to_room(a: AvatarController, at: Vector2, stock: int) -> void:
	var game := _indoors()
	var id := MapPick.house_near(game, at)
	game.enter_saved({"gebaeude": id, "stock": stock})
	var site: int = game._by_id.get(id, -1)
	await create_timer(8.0).timeout
	var room := game.streamer.room_of(site) if site >= 0 else null
	if room == null:
		print("COST no room")
		return
	_allow_jumps()
	a.position = room.to_global(MapPick.free_spot(room, stock, at))
	await create_timer(6.0).timeout
	print("COST place ", game.place, " rooms ", game.streamer.loaded().size())


## Passes of the picture and the empty scene.
func _passes() -> Array:
	var out := []
	var env: Environment = _figure().camera.environment
	if env == null:
		env = _scene.get_node("NightEnvironment").environment
	for p: String in ["volumetric_fog", "fog", "glow", "ssao", "ssr"]:
		if env.get(p + "_enabled"):
			out.append([p, func(on: bool): env.set(p + "_enabled", on)])
	var both := func(on: bool):
		env.ssao_enabled = on
		env.ssr_enabled = on
	out.append(["ssao and ssr", both])
	var draw := func(kind: Viewport.DebugDraw) -> Callable:
		return func(on: bool): _view.debug_draw = Viewport.DEBUG_DRAW_DISABLED if on else kind
	out.append(["materials (unshaded)", draw.call(Viewport.DEBUG_DRAW_UNSHADED)])
	for pixels: float in [2.0, 4.0, 64.0]:
		var coarser := func(on: bool): _view.mesh_lod_threshold = 1.0 if on else pixels
		out.append(["stages from %d px" % pixels, coarser])
	var all := _scene.get_children().filter(func(n: Node) -> bool: return n is Node3D and n.visible)
	all = all.filter(func(n: Node) -> bool: return not (n is Camera3D or n is AvatarController))
	out.append(["everything", _shown.bind(all)])
	return out


## [name, Callable(on)] of everything that can be switched off.
func _parts() -> Array:
	var out := []
	for name: String in ["Buildings", "CityLife"]:
		var kinds := _kinds(_scene.get_node(name))
		for k: String in kinds:
			out.append(["%s %s x%d" % [name.left(4), k, kinds[k].size()], _shown.bind(kinds[k])])
	for c: Node in _scene.get_children():
		if (
			c is Node3D
			and c.visible
			and not (c is Camera3D or c is Light3D or c is AvatarController)
		):
			out.append([String(c.name), _shown.bind([c])])
	var lights := _scene.find_children("*", "Light3D", true, false)
	out.append(["all shadows", func(on: bool): _shadows(lights, on)])
	var small := lights.filter(func(l: Node) -> bool: return not l is DirectionalLight3D)
	small = small.filter(func(l: Node3D) -> bool: return l.visible)
	out.append(["small lights %d" % small.size(), _shown.bind(small)])
	out.append(["scripts", _scripts])
	out.append(["3D pixels /4", func(on: bool): _view.scaling_3d_scale *= 2.0 if on else 0.5])
	return out


## Children of [param top] by what they are: the near, far and other stacks of the buildings,
## everything else by script or class.
func _kinds(top: Node) -> Dictionary:
	var out := {}
	for c: Node in top.get_children():
		if not (c is Node3D and c.visible):
			continue
		var s := String(c.name)
		var script := c.get_script() as Script
		var kind := c.get_class() if script == null else script.resource_path.get_file()
		if top is CityBuildings and c is MultiMeshInstance3D:
			kind = "far" if s.ends_with(BuildingBatch.FERN) else "near"
			if BuildingBatch.PLANT_END.has(s.get_slice("_", 0)):
				kind = "plants"
			elif s.ends_with("_schatten"):
				kind = "shade"
		out[kind] = out.get(kind, []) + [c]
	return out


func _shown(on: bool, nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.visible = on


func _shadows(lights: Array, on: bool) -> void:
	for l in lights:
		if not is_instance_valid(l):
			continue
		if not on:
			l.set_meta(&"had", l.shadow_enabled)
		l.shadow_enabled = on and bool(l.get_meta(&"had", false))


func _scripts(on: bool) -> void:
	_scene.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _measure(label: String, place: String) -> void:
	var a := _figure()
	var rid := _view.get_viewport_rid()
	var worst := 0.0
	var each := []
	var sum := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	var turn: float = a.camera.yaw
	for dir: int in _dirs:
		a.camera.yaw = turn + dir * PI / 2.0
		for i: int in SETTLE:
			await process_frame
		if not _pictures.is_empty() and not place.is_empty():
			var file := "%s_%s_%d.png" % [_pictures, place.validate_filename(), dir]
			_view.get_texture().get_image().save_png(file)
			for i: int in 10:
				await process_frame
		var t0 := Time.get_ticks_usec()
		for i: int in FRAMES:
			await process_frame
			sum[1] += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			sum[2] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			sum[3] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			sum[3] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		worst = maxf(worst, ms / FRAMES)
		each.append("%.1f" % (ms / FRAMES))
		sum[0] += ms
		sum[4] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum[5] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	a.camera.yaw = turn
	var n := float(_dirs.size() * FRAMES)
	var line := "COST %-24s frame %5.1f worst %5.1f  draw-cpu %5.1f  gpu %5.1f  scripts %5.1f ms"
	line += "  calls %6d  tris %5.2f M"
	var v := [
		label,
		sum[0] / n,
		worst,
		sum[1] / n,
		sum[2] / n,
		sum[3] / n,
		sum[4] / _dirs.size(),
		sum[5] / 1e6 / _dirs.size()
	]
	print(line % v)
	if not place.is_empty():
		print("COST directions ", each)
