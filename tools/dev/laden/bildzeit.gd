extends RefCounted
## Frame time and drawing load with and without the contents of a shop.

const FRAMES := 60
const ROUNDS := 4
## Time for the city around to finish loading.
const SETTLE_S := 4.0


## One line about [param shop], as seen from where the camera is now: medians of alternating
## rounds, so what else happens on the machine or in the city hits both alike.
static func of(tree: SceneTree, shop: StoreView) -> String:
	Engine.max_fps = 0
	await tree.create_timer(SETTLE_S).timeout
	var times := [[], []]
	var load_text := ["", ""]
	for i: int in ROUNDS * 2:
		_show(shop, i % 2 == 0)
		for skip: int in 5:
			await tree.process_frame
		for k: int in FRAMES:
			var t := Time.get_ticks_usec()
			await tree.process_frame
			times[i % 2].append((Time.get_ticks_usec() - t) / 1000.0)
		load_text[i % 2] = _drawn()
	_show(shop, true)
	for list: Array in times:
		list.sort()
	@warning_ignore("integer_division")
	var mid := FRAMES * ROUNDS / 2
	var n := (shop.plan["faecher"] as Array).size()
	return (
		"mit Laden %.1f ms (%s), ohne %.1f ms (%s), %d Fächer"
		% [times[0][mid], load_text[0], times[1][mid], load_text[1], n]
	)


## Its parts, not the shop itself: [StoreRooms] decides about that in every step.
static func _show(shop: StoreView, on: bool) -> void:
	for part: Node in shop.get_children():
		if part is Node3D:
			(part as Node3D).visible = on


static func _drawn() -> String:
	var calls := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var tris := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	return "%d Aufrufe, %.2f Mio. Dreiecke" % [calls, tris / 1e6]
