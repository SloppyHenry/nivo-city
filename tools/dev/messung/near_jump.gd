@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## Near stages after jumps of the camera and on the way play -> map editor -> play. Window, own HOME:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/near_jump.gd \
##     <map folder or "nivo"> <picture prefix> <x,z> <x,z> ...
## Prints per jump the frames and ms until every close house is fine, then "NEAR done".

const MapPick := preload("res://tools/dev/messung/map_pick.gd")
const LIMIT := 600

var _view: SubViewport
var _cam := Camera3D.new()
var _city: CityBuildings
var _field: HeightField


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not MapPick.begin(args[1]):
		quit(1)
		return
	await _loading()
	_view = current_scene.get_node("PixelViewport/SubViewport")
	_city = current_scene.find_child("Buildings", true, false) as CityBuildings
	var map := MapSource.map_for(CityBuildings.PLAN)
	_field = TerrainCodec.decode(map.terrain) if not map.terrain.is_empty() else null
	_view.get_node("Scene3D").add_child(_cam)
	_cam.far = _view.get_camera_3d().far
	for i: int in range(3, args.size()):
		var p := args[i].split_floats(",")
		await _jump("jump%d" % (i - 2), Vector2(p[0], p[1]))
		await _shot("%s_jump%d" % [args[2], i - 2])
	await _editor(args[2])
	print("NEAR done")
	root.get_node(^"SceneRouter").call(&"quit_clean")


func _loading() -> void:
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame


func _jump(label: String, at: Vector2) -> void:
	var y := _field.height_at(at.x, at.y) if _field != null else 0.0
	_cam.global_position = Vector3(at.x, y + 2.0, at.y)
	_cam.make_current()
	var t0 := Time.get_ticks_msec()
	var frames := 0
	var longest := 0
	var last := t0
	while frames < LIMIT:
		await process_frame
		frames += 1
		longest = maxi(longest, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
		if frames > 2 and _city.stages.coarse() == 0:
			break
	print("NEAR %s fine after %d frames, %d ms, longest %d" % [label, frames, last - t0, longest])


func _editor(prefix: String) -> void:
	var build := current_scene.find_child("BuildMode", true, false) as BuildMode
	_cam.clear_current()
	GameContext.play_only = false  # a save blocks the way to the editor
	current_scene.find_child("GameSession", true, false).call(&"return_to_build")
	for i: int in 240:
		await process_frame
	print("NEAR editor: mode %d, near stages %d, missing %d" % [build.mode, _near(), _bare()])
	await _shot(prefix + "_editor")
	WorldLoader.play(build)
	await _loading()
	for i: int in 60:
		await process_frame
	print(
		(
			"NEAR play again: mode %d, near stages %d, coarse %d"
			% [build.mode, _near(), _city.stages.coarse()]
		)
	)
	await _shot(prefix + "_again")


## Near stages that stand.
func _near() -> int:
	return _city.get_children().filter(func(n: Node) -> bool: return _stage(n) == "near").size()


## Far stages without a near one that are hidden: a hole in the city.
func _bare() -> int:
	return (
		_city
		. get_children()
		. filter(
			func(n: Node) -> bool: return n.has_meta(NearStages.META_ALONE) and not n.get("visible")
		)
		. size()
	)


func _stage(n: Node) -> String:
	if not n is MultiMeshInstance3D or n.name.ends_with("_schatten"):
		return ""
	return "far" if n.name.ends_with("_fern") else "near"


func _shot(path: String) -> void:
	for i: int in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path + ".png")
