extends SceneTree
## Cost of a new map by size: build time, load time of the world, memory and frame time at the start.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/map_size_cost.gd \
##       <size_km> <leer|generiert|folder of a map> [picture.jpg]

## Seconds until the streamed surroundings are complete, then seconds of measuring.
const SETTLE := 25.0
const MEASURE := 10.0


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args().slice(1)
	var km := int(args[0])
	var kind := StringName(args[1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var t := Time.get_ticks_msec()
	var folder := String(kind)
	var map := (
		MapStore.load_map(folder)
		if folder.is_absolute_path()
		else MapTemplates.create(kind, km, 7, "Messung")
	)
	var dir := MapStore.user_dir("groesse_%d_%s" % [km, folder.get_file()])
	if not MapStore.save_map(map, dir):
		printerr("; ".join(MapStore.last_errors))
		quit(1)
		return
	var made := Time.get_ticks_msec() - t
	MapSource.active_dir = dir
	MapSource.reset()
	t = Time.get_ticks_msec()
	change_scene_to_file("res://src/world/world.tscn")
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	await process_frame
	var loaded := Time.get_ticks_msec() - t
	await create_timer(SETTLE).timeout
	var times: Array[float] = []
	var end := Time.get_ticks_usec() + int(MEASURE * 1e6)
	var last := Time.get_ticks_usec()
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print(
		(
			"GROESSE %d km %s (%d x %d m): anlegen %d ms, laden %d ms, "
			% [km, kind, map.size.x, map.size.y, made, loaded]
		),
		(
			"Bild Mitte %.1f ms, 99%% %.1f ms, "
			% [times[times.size() / 2], times[times.size() * 99 / 100]]
		),
		(
			"Speicher %d MB, Grafik %d MB"
			% [
				_mb(OS.get_static_memory_usage()),
				_mb(int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
			]
		)
	)
	if args.size() > 2:
		var img := root.get_texture().get_image()
		img.resize(800, 450)
		img.save_jpg(args[2], 0.8)
	quit()


static func _mb(bytes: int) -> int:
	return bytes / 1048576
