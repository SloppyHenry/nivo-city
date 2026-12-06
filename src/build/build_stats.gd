class_name BuildStats
extends RefCounted
## Numbers of the build mode status line: draw calls of the world view, fps, camera height.


## Draw calls of the last frame of SubViewport [sv].
static func draw_calls(sv: SubViewport) -> int:
	return int(
		RenderingServer.viewport_get_render_info(
			sv.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	)


## Text of the status line.
static func text(map_name: String, height: float, calls: int, far: bool) -> String:
	var tail := "  · Fernstufe" if far else ""
	return (
		"%s · Höhe %d m · %d Draw Calls · %d fps%s"
		% [map_name, roundi(height), calls, roundi(Engine.get_frames_per_second()), tail]
	)
