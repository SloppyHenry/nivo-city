@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends "res://tools/dev/messung/player_cost.gd"
## Does anything visible vanish behind the walls and the tall furniture of a room
## ([RoomOccluder], [PieceOccluder])? Stops the time inside a building and compares the picture
## with and without occlusion culling from random places; also the draw calls without occluders,
## with the walls alone and with the furniture. Window, places as in `player_cost.gd`:
##   ... -- res://tools/dev/messung/room_occluder_check.gd <map> [views=<n>] room:<x>,<z>[,<floor>] ...
## Differing pairs go to `.tmp/`; result: lines "ROOM ...".

const SWITCH := 10
## Mean squared error above the noise (before and after the other picture) that counts as a difference.
const LIMIT := 0.15

var _views := 30


func _place(arg: String) -> void:
	if arg.begins_with("views="):
		_views = int(arg.trim_prefix("views="))
		return
	var n := arg.get_slice(":", 1).split_floats(",")
	var at := Vector2(n[0], n[1])
	var a := _figure()
	_allow_jumps()
	a.position = Vector3(at.x, a.position.y, at.y)
	await create_timer(6.0).timeout
	var stock := int(n[2]) if n.size() > 2 else 0
	await _to_room(a, at, stock)
	var room := _room_here()
	if room == null:
		return
	seed(1)
	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.environment = a.camera.environment
	_scene.add_child(cam)
	cam.make_current()
	Engine.time_scale = 0.0
	var hiders := room.find_children("*", "PieceOccluder", true, false)
	var sum := [0, 0, 0]
	var bad := 0
	for i: int in _views:
		_aim(cam, room, stock)
		bad += int(await _differs(arg, i, hiders, sum))
	var mean := sum.map(func(s: int) -> int: return s / _views)
	print(
		(
			"ROOM %s %s tall=%d calls none/walls/furniture=%s different=%d/%d"
			% [arg, room.model.key, hiders.size(), mean, bad, _views]
		)
	)
	Engine.time_scale = 1.0
	cam.queue_free()
	a.camera.make_current()


## The room the figure stands in (its neighbour may be loaded too).
func _room_here() -> InteriorRoom:
	var game := MapPick.indoors(self)
	for i: int in game.streamer.site_count():
		var room := game.streamer.room_of(i)
		if room != null and room.contains(_figure().position):
			return room
	return null


## Behind a figure at a random free place, stopped by the walls as in the game: a camera inside
## a thing would look out through its sides, which hide all the same.
func _aim(cam: Camera3D, room: InteriorRoom, stock: int) -> void:
	var space := room.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = 0.35
	var box := room.model.inside
	for attempt: int in 40:
		var p := room.to_global(box.position + box.size * Vector3(randf(), 0.0, randf()))
		var head := room.to_global(MapPick.free_spot(room, stock, Vector2(p.x, p.z)))
		head.y += 1.5
		ball.transform = Transform3D(Basis(), head)
		if space.intersect_shape(ball, 1).is_empty():
			cam.rotation = Vector3(randf_range(-0.3, 0.2), randf() * TAU, 0.0)
			cam.position = InteriorBody.clip_camera(space, head, head + cam.basis.z * 3.0)
			return


func _differs(arg: String, index: int, hiders: Array, sum: Array) -> bool:
	_view.use_occlusion_culling = true
	_shown(false, hiders)
	await _frames(SETTLE)
	sum[1] += _calls()
	var walls := await _picture()
	_shown(true, hiders)
	await _frames(SETTLE)  # the renderer takes up a changed occluder in the background
	var with := await _picture()
	_view.use_occlusion_culling = false
	await _frames(SWITCH)
	sum[0] += _calls()
	var without := await _picture()
	_view.use_occlusion_culling = true
	await _frames(SWITCH)
	sum[2] += _calls()
	var again := await _picture()  # screens and signs go on blinking
	var noise := float(with.compute_image_metrics(again, false)["mean_squared"])
	var gap := float(again.compute_image_metrics(without, false)["mean_squared"])
	var pieces := float(walls.compute_image_metrics(again, false)["mean_squared"])
	if maxf(gap, pieces) <= noise + LIMIT:
		return false
	print("ROOM   %d noise=%.3f gap=%.3f by the furniture %.3f" % [index, noise, gap, pieces])
	var file := ".tmp/room_%s_%d_%%s.png" % [arg.validate_filename(), index]
	again.save_png(file % "with")
	without.save_png(file % "without")
	return true


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _picture() -> Image:
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()


func _calls() -> int:
	return RenderingServer.viewport_get_render_info(
		_view.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
