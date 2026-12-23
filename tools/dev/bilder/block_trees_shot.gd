extends SceneTree
## Block trees (`neonpixel-blockbaeume`) where the planners put them in the real city, on a
## clear night and in snow (the game has no daylight). Needs a window. Writes
## `.tmp/shots/baum_<weather>_<model>.png`.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/dev/bilder/block_trees_shot.gd [schnee] [<model> …]
## "schnee" takes only the snow pictures; names of models replace [constant MODELS].
## Dynamically typed (autoloads).

const DIR := "res://.tmp/shots"
const MODELS: Array[String] = [
	"turmbaum_neon_laub",
	"turmbaum_neon_holz",
	"kapselbirke_neon_laub",
	"stufenbaum_mittel_neon_laub",
	"stufenbaum_mittel_luft_neon_holz",
	"stufenbaum_schmal_neon_laub",
	"stufenbaum_schmal_luft_neon_laub",
	"stufenbaum_breit_luft_neon_laub",
	"plattenbaum_neon_laub",
	"schwungbaum_neon_laub",
	"blockkrone_gruen",
	"dachbaum_neon_laub",
]
const WARM_SECONDS := 25.0

var _cam := Camera3D.new()
var _spots := {}
var _models: Array[String] = MODELS
var _snow_only := false


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # screen may be off
	DirAccess.make_dir_recursive_absolute(DIR)
	var named: Array[String] = []
	named.assign(OS.get_cmdline_user_args().slice(1))  # the first one is this script
	_snow_only = named.has("schnee")
	named.erase("schnee")
	if not named.is_empty():
		_models = named
	change_scene_to_file("res://src/world/world.tscn")
	_run.call_deferred()


func _run() -> void:
	await create_timer(WARM_SECONDS).timeout
	var city: Node = current_scene.find_child("CityLife", true, false)
	city.add_child(_cam)
	_cam.fov = 55.0
	var hud: Node = current_scene.find_child("Hud", true, false)
	for c: Node in hud.get_children() if hud != null else []:
		if c is CanvasItem:
			(c as CanvasItem).visible = false
	_collect(root)
	for model: String in _models:
		print("BAUM %s: %d Stück" % [model, (_spots.get(model, []) as Array).size()])
	if not _snow_only:
		await _series("klar")
	await _series("schnee")
	print("BAUM fertig")
	quit()


## Positions of every planted block tree, from the near stages of the plant tiles.
func _collect(node: Node) -> void:
	for model: String in _models:
		if str(node.name).begins_with("baeume_%s_" % model):
			for part: Node in node.get_children():
				if part is MultiMeshInstance3D:
					var mm := (part as MultiMeshInstance3D).multimesh
					for i: int in mm.instance_count:
						var at: Vector3 = (
							(part as Node3D).global_transform * mm.get_instance_transform(i).origin
						)
						(_spots.get_or_add(model, []) as Array).append(at)
	for c: Node in node.get_children():
		_collect(c)


func _series(weather: String) -> void:
	WeatherView.forced = weather  # looks as if it had lasted for hours
	await create_timer(20.0).timeout
	while SnowCaps.is_busy():  # the cushions come from worker threads, late on a busy machine
		await create_timer(1.0).timeout
	for model: String in _models:
		var list: Array = _spots.get(model, [])
		if list.is_empty():
			continue
		list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length() < b.length())
		var at: Vector3 = list[mini(3, list.size() - 1)]  # downtown, between the houses
		var eye := at + _free_side(at) * 10.0 + Vector3.UP * 2.2
		_cam.look_at_from_position(eye, at + Vector3.UP * 2.6)
		_cam.make_current()
		await create_timer(1.5).timeout
		for _i: int in 6:
			await process_frame
		root.get_texture().get_image().save_png("%s/baum_%s_%s.png" % [DIR, weather, model])


## Direction in which nothing solid stands between tree and camera.
func _free_side(at: Vector3) -> Vector3:
	var space := (_cam.get_world_3d() as World3D).direct_space_state
	for k: int in 12:
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12.0 + 0.4)
		var from := at + Vector3.UP * 3.0 + side * 1.5
		var query := PhysicsRayQueryParameters3D.create(from, from + side * 13.0)
		if space.intersect_ray(query).is_empty():
			return side
	return Vector3.RIGHT
