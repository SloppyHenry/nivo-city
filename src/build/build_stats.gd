class_name BuildStats
extends RefCounted
## Numbers of the build mode status line: pointer position and height; behind F3 frame
## rate, draw calls of the world view and camera height.


## Draw calls of the last frame of SubViewport [sv].
static func draw_calls(sv: SubViewport) -> int:
	return int(
		RenderingServer.viewport_get_render_info(
			sv.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	)


## Pointer position, terrain height and the F3 numbers into the status line of [param m].
static func show(m: BuildMode, sv: SubViewport) -> void:
	var spot: Variant = m.pointer.last_hit
	var h := 0.0
	if spot != null and m.terrain.field != null:
		var p: Vector2 = spot
		h = m.terrain.field.height_at(p.x, p.y)
	m.dock.set_pointer(spot, h)
	m.dock.set_debug(text(m.cam.height, draw_calls(sv), m.visuals.stage.far))


## F3 text: frame rate, draw calls, camera height.
static func text(height: float, calls: int, far: bool) -> String:
	var tail := " · Fernstufe" if far else ""
	return (
		"%d FPS · %d Draw Calls · Kamera %d m%s"
		% [roundi(Engine.get_frames_per_second()), calls, roundi(height), tail]
	)
