extends SceneTree
## Pictures of the labels on bottles and cans: open fridges, wine cooler and pizza box, near and
## from the distance of the game camera, plus draw calls and frame time of a room full of them.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd --
##     res://tools/dev/bilder/label_shot.gd
## Older models in res://vorher_tmp/<name>.glb (imported) are shown the same way for comparison.
## Images: res://.tmp/shots/label_*.png. End: "LABEL SHOT fertig".

const OUT := "res://.tmp/shots/label_%s.png"
const BEFORE := "res://vorher_tmp/%s.glb"
const AFTER := "res://assets/models/innen/wohnungsmoebel/%s.glb"
const PIECES := [
	"kuehlschrank_mini",
	"kuehlschrank",
	"kuehlschrank_retro",
	"kuehlschrank_sidebyside",
	"kuehlschrank_kapsel_neon",
	"kuehlschrank_schrott",
	"kueche_luxus_insel",
	"pizzakarton_bier_schrott",
]
## Room of the measurement: rows and columns of open fridges.
const ROWS := 6
const COLUMNS := 10
const WARM_UP := 90
const FRAMES := 240

var _root: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	# the settings switch vsync on again; without a real screen every frame then takes a second
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_stage()
	for old: bool in [true, false]:
		var tag := "vorher" if old else "nachher"
		if old and not ResourceLoader.exists(BEFORE % PIECES[0]):
			continue
		for teil: String in PIECES:
			_clear()
			_put(teil, old, Vector3.ZERO)
			var high := 0.15 if teil.begins_with("pizza") else 0.75
			await _shot("%s_%s_nah" % [teil, tag], Vector3(0.25, high + 0.35, -1.5), high)
			await _shot("%s_%s_spiel" % [teil, tag], Vector3(0.9, 1.9, -3.2), high)
		await _measure(old, tag)
	print("LABEL SHOT fertig")
	quit()


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.AMBIENT
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.45
	root.add_child(env)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.6, 2.2, -1.8)
	lamp.omni_range = 6.0
	lamp.light_energy = 1.6
	root.add_child(lamp)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	root.add_child(_cam)


func _clear() -> void:
	if _root != null:
		_root.free()
	_root = Node3D.new()
	root.add_child(_root)


func _put(teil: String, old: bool, at: Vector3) -> void:
	var file := (BEFORE if old else AFTER) % teil
	var node := (load(file) as PackedScene).instantiate() as Node3D
	_root.add_child(node)
	node.position = at
	for part: Node in node.find_children("*", "Node3D", true, false):
		if String(part.name).ends_with("_fern"):
			(part as Node3D).visible = false
		var extras: Dictionary = part.get_meta("extras", {})
		if extras.has("oeffnen_grad"):
			(part as Node3D).rotation.y = deg_to_rad(float(extras["oeffnen_grad"]))


func _shot(name: String, from: Vector3, high: float) -> void:
	_cam.position = from
	_cam.look_at(Vector3(0.0, high, 0.0))
	for i: int in 8:
		await process_frame
	root.get_texture().get_image().save_png(OUT % name)


## Draw calls and render time with the room full of open fridges.
func _measure(old: bool, tag: String) -> void:
	_clear()
	for i: int in ROWS * COLUMNS:
		var at := Vector3((i % COLUMNS - 4.5) * 1.3, 0.0, floorf(float(i) / COLUMNS) * 1.4)
		_put(PIECES[i % 5], old, at)
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	await _shot("raum_%s" % tag, Vector3(0.0, 2.6, -5.0), 0.9)
	for i: int in WARM_UP:
		await process_frame
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for i: int in FRAMES:
		await process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(view))
	gpu.sort()
	cpu.sort()
	var calls := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var tris := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	print(
		(
			"LABEL %s: %d draw calls, %d primitives, gpu %.3f ms, cpu %.3f ms (median)"
			% [tag, calls, tris, gpu[FRAMES / 2], cpu[FRAMES / 2]]
		)
	)
