extends SceneTree
## B0-Spike, Messung 2 und 3: ganze Karte von einer Bau-Kamera aus (schräg 60°, wie
## EditorCamera) in 250/500/900 m Höhe. Modi: "heute" (Spiel unverändert, nur Kamera),
## "ohne-sichtgrenzen" (alle visibility_range aus, Worst Case), "hlod" (Gebäude durch
## Kachel-Quader ersetzt). Bürger:innen und Verkehr aus wie im Gebäude-Editor.
## Start (braucht Fenster, nicht headless):
##   godot --path . --script tools/dev/abnahme/b0_overview.gd [-- raw]
## Reine Messung; Ergebnisse in der Konsole, Bilder nach .gyro_tmp/shots/b0_*.png.

const SHOT_DIR := ".gyro_tmp/shots/"
const HEIGHTS: Array[float] = [250.0, 500.0, 900.0]
const MODES: Array[String] = ["heute", "ohne-sichtgrenzen", "hlod"]
## Kartenmitte (x −1000…1900, z −560…1550).
const CENTER := Vector2(450.0, 495.0)
const PITCH := -60.0
const SETTLE := 45
const SAMPLE := 120

var _frames := 0
var _cam: Camera3D = null
var _scene3d: Node3D = null
var _sv: SubViewport = null
var _job := -1
var _phase_frame := 0
var _sum_gpu := 0.0
var _sum_cpu := 0.0
var _t0 := 0
var _hlod_nodes := 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == 90:
		_prepare()
	if _frames > 90:
		return _step()
	return false


func _prepare() -> void:
	_sv = _find_sv(current_scene)
	_scene3d = _sv.get_node("Scene3D") as Node3D
	for n: String in ["Citizens", "Vehicles"]:
		var node := current_scene.find_child(n, true, false)
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED
			(node as Node3D).visible = false
	# Ingame-Sound aus: Master-Bus stumm, Ambiente-Schleife anhalten.
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var amb := current_scene.find_child("Ambience", true, false)
	if amb != null:
		amb.process_mode = Node.PROCESS_MODE_DISABLED
	var hud := current_scene.find_child("Hud", true, false) as CanvasLayer
	if hud != null:
		hud.visible = false
	_cam = Camera3D.new()
	_cam.far = 4000.0
	_cam.fov = 50.0
	_scene3d.add_child(_cam)
	_cam.make_current()
	RenderingServer.viewport_set_measure_render_time(_sv.get_viewport_rid(), true)
	print("B0 render=%s fenster=%s" % [_sv.size, DisplayServer.window_get_size()])
	_next_job()


func _step() -> bool:
	_phase_frame += 1
	if _phase_frame == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _phase_frame == SETTLE:
		_t0 = Time.get_ticks_usec()
		_sum_gpu = 0.0
		_sum_cpu = 0.0
	if _phase_frame > SETTLE:
		var rid := _sv.get_viewport_rid()
		_sum_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_sum_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	if _phase_frame == SETTLE + SAMPLE:
		_report()
		return _next_job()
	return false


## Nächster Auftrag = (Modus, Höhe); false, solange noch Aufträge übrig sind.
func _next_job() -> bool:
	_job += 1
	_phase_frame = 0
	if _job >= MODES.size() * HEIGHTS.size():
		return true
	var mode: String = MODES[_job / HEIGHTS.size()]
	if _job % HEIGHTS.size() == 0:
		_switch_mode(mode)
	_place(HEIGHTS[_job % HEIGHTS.size()])
	return false


func _place(h: float) -> void:
	var back := h / tan(deg_to_rad(-PITCH))
	_cam.rotation_degrees = Vector3(PITCH, 0.0, 0.0)
	_cam.position = Vector3(CENTER.x, h, CENTER.y + back)


func _switch_mode(mode: String) -> void:
	if mode == "ohne-sichtgrenzen" or mode == "hlod":
		for gi: Node in _scene3d.find_children("*", "GeometryInstance3D", true, false):
			var g := gi as GeometryInstance3D
			g.visibility_range_begin = 0.0
			g.visibility_range_end = 0.0
	if mode == "hlod":
		_enable_hlod()


## Gebäude-MultiMeshes aus, dafür ein Quader-Mesh je 128-m-Kachel.
func _enable_hlod() -> void:
	var buildings := _scene3d.get_node("Buildings") as CityBuildings
	for gi: Node in buildings.find_children("*", "GeometryInstance3D", true, false):
		if gi is MultiMeshInstance3D or gi.get_parent() != buildings:
			(gi as GeometryInstance3D).visible = false
	var t0 := Time.get_ticks_usec()
	var hlod := B0Hlod.build(buildings.placements)
	_hlod_nodes = hlod.get_child_count()
	_scene3d.add_child(hlod)
	print(
		(
			"B0 hlod gebaut: %d Kacheln, %d Gebaeude, %.0f ms"
			% [_hlod_nodes, buildings.placements.size(), float(Time.get_ticks_usec() - t0) / 1000.0]
		)
	)


func _report() -> void:
	var ms := float(Time.get_ticks_usec() - _t0) / 1000.0 / float(SAMPLE)
	var rid := _sv.get_viewport_rid()
	var dc := RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	var prims := RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var objs := RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME
	)
	var shadow := RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	var mode: String = MODES[_job / HEIGHTS.size()]
	var h: float = HEIGHTS[_job % HEIGHTS.size()]
	print(
		(
			"B0 MESSUNG modus=%s hoehe=%.0f drawcalls=%d schatten_dc=%d primitive=%d "
			+ (
				"objekte=%d frame=%.2f ms fps=%.1f gpu=%.2f cpu=%.2f"
				% [
					mode,
					h,
					dc,
					shadow,
					prims,
					objs,
					ms,
					1000.0 / ms,
					_sum_gpu / SAMPLE,
					_sum_cpu / SAMPLE
				]
			)
		)
	)
	var img := root.get_texture().get_image()
	img.save_png("%sb0_%s_%d.png" % [SHOT_DIR, mode, int(h)])


func _find_sv(n: Node) -> SubViewport:
	if n is SubViewport:
		return n as SubViewport
	for c: Node in n.get_children():
		var r := _find_sv(c)
		if r != null:
			return r
	return null
