extends SceneTree
## Does anything visible vanish behind the occluders of the houses ([HouseOccluder])? Stops the
## time in a real game and compares the picture with and without occlusion culling at many
## places on the streets. Needs a window; result: lines "OCC ...", differing pairs as pictures.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/dev/messung/occluder_check.gd [places:<n>] [out:<prefix>]

const Views := preload("res://tools/dev/messung/scene_cost_views.gd")
## Camera heights (m) above the street, one after the other.
const HEIGHTS: Array[float] = [1.7, 3.0, 12.0, 45.0]
## Places are at most this far (m) from the player.
const REACH := 350.0
## Frames until levels of detail and fog have settled after a jump and after switching.
const SETTLE := 24
const SWITCH := 12
## Mean squared error above the noise of two equal pictures that counts as a difference.
const LIMIT := 0.15

var _places := 80
var _out := ".tmp/occ"
var _sv: SubViewport


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		match arg.get_slice(":", 0):
			"places":
				_places = int(arg.get_slice(":", 1))
			"out":
				_out = arg.get_slice(":", 1)
	_run()


func _run() -> void:
	seed(1)
	LocalAccounts.current = {"konto": "konto_dev", "nick": "Dev"}  # without the login form
	Engine.set_meta(&"weather_forced", "klar")
	AudioServer.set_bus_mute(0, true)
	GameContext.reset()
	GameContext.play_only = true
	SceneRouter.go_to("res://src/build/build_world.tscn")
	while WorldLoadScreen.current == null:
		await process_frame
	while WorldLoadScreen.current != null:
		await process_frame
	_sv = current_scene.get_node("PixelViewport/SubViewport") as SubViewport
	await Views.new(current_scene).enter("innenstadt")
	Engine.time_scale = 0.0
	var spots := _spots()
	var bad := 0
	for i: int in spots.size():
		bad += int(await _differs(i, spots[i]))
	print("OCC places=%d different=%d" % [spots.size(), bad])
	quit()


## Places on the streets around the player with a random direction to look in.
func _spots() -> Array[Transform3D]:
	var life := current_scene.find_child("CityLife", true, false) as CityLife
	var streets := current_scene.find_child("Streets", true, false) as StreetBuilder
	var near: Array[Vector3] = []
	for r: StreetPlanData.Poly in streets.plan.roads:
		for i: int in r.points.size() - 1:
			for k: int in 8:
				var p := r.points[i].lerp(r.points[i + 1], k / 8.0)
				if Vector2(p.x, p.z).length() < REACH:
					near.append(p)
	var out: Array[Transform3D] = []
	for i: int in _places:
		var p := near[randi() % near.size()]
		p.y = life.road.ground_at(p.x, p.z) + HEIGHTS[i % HEIGHTS.size()]
		var turn := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, randf_range(-0.3, 0.1))
		out.append(Transform3D(turn, p))
	return out


func _differs(index: int, at: Transform3D) -> bool:
	_sv.get_camera_3d().global_transform = at
	_sv.use_occlusion_culling = true
	await _frames(SETTLE)
	var with := await _picture()
	var calls := _calls()
	await _frames(SWITCH)
	var again := await _picture()
	_sv.use_occlusion_culling = false
	await _frames(SWITCH)
	var without := await _picture()
	var noise := float(with.compute_image_metrics(again, false)["mean_squared"])
	var found: Dictionary = again.compute_image_metrics(without, false)
	var gap := float(found["mean_squared"])
	print(
		(
			"OCC %d height=%.1f calls=%d/%d noise=%.3f gap=%.3f max=%.0f"
			% [index, at.origin.y, calls, _calls(), noise, gap, found["max"]]
		)
	)
	if gap <= noise + LIMIT:
		return false
	again.save_png("%s_%d_mit.png" % [_out, index])
	without.save_png("%s_%d_ohne.png" % [_out, index])
	return true


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _picture() -> Image:
	await RenderingServer.frame_post_draw
	return _sv.get_texture().get_image()


func _calls() -> int:
	return RenderingServer.viewport_get_render_info(
		_sv.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
