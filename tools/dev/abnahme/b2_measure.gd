extends SceneTree
## B2-Messung: Bau-Kamera über der ganzen Karte (250/500/900 m) und Fahr-Ansicht, dazu die
## Umschaltzeit Bauen ↔ Spielen. Braucht ein Fenster (nicht headless).
##   godot --path . --script tools/dev/abnahme/b2_measure.gd -- build   # build_world.tscn
##   godot --path . --script tools/dev/abnahme/b2_measure.gd -- base  # world.tscn, Fahr-Ansicht
## Ergebnis: Zeilen "B2 MESSUNG ..." in der Konsole, Bilder .gyro_tmp/shots/b2_*.png.

const SHOT_DIR := ".gyro_tmp/shots/"
const HEIGHTS: Array[float] = [250.0, 500.0, 900.0]
## Höhen der Übergangsbilder (Nah ↔ Fern).
const TRANSITION: Array[float] = [300.0, 380.0, 470.0, 600.0]
const SETTLE := 60
const SAMPLE := 120

var _args := OS.get_cmdline_user_args()
var _build := false
var _frames := 0
var _job := -1
var _pf := 0
var _t0 := 0
var _sv: SubViewport = null
## Untypisiert: mit --script sind die Autoloads beim Übersetzen noch nicht da.
var _bm: Node = null
var _label := ""
var _scene0: Node = null


func _initialize() -> void:
	_build = "base" not in _args
	var path := "res://src/build/build_world.tscn" if _build else "res://src/world/world.tscn"
	change_scene_to_file(path)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == 150:
		_prepare()
	if _frames > 150:
		return _step()
	return false


func _prepare() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_scene0 = current_scene
	_sv = current_scene.find_child("SubViewport", true, false) as SubViewport
	if _build:
		_bm = current_scene.get_node("BuildMode")
	print("B2 render=%s fenster=%s" % [_sv.size, DisplayServer.window_get_size()])
	_next()


func _step() -> bool:
	_pf += 1
	if _pf == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _pf == SETTLE:
		_t0 = Time.get_ticks_usec()
	if _pf == SETTLE + SAMPLE:
		_report()
		return _next()
	return false


## Aufträge: Bauen 250/500/900, dann Spielen (Umschalten messen), dann Bauen zurück.
func _next() -> bool:
	_job += 1
	_pf = 0
	if not _build:
		if _job > 0:
			return true
		_label = "fahr-vorher"
		_place_car_like_build()
		return false
	if _job >= HEIGHTS.size() + 2 and _job < HEIGHTS.size() + 6:
		var h: float = TRANSITION[_job - HEIGHTS.size() - 2]
		_bm.call("enter_build")
		_bm.get("cam").call("jump_to", Vector2(450.0, 330.0), h)
		_label = "uebergang-%d" % int(h)
		return false
	if _job < HEIGHTS.size():
		var cam: Node = _bm.get("cam")
		var map: Object = _bm.get("map")
		cam.call("jump_to", (map.get("bounds") as Rect2).get_center(), HEIGHTS[_job])
		_label = "bauen-%d" % int(HEIGHTS[_job])
		_bm.get("visuals").get("overlay").set("visible", "noov" not in _args)
	elif _job == HEIGHTS.size():
		var t := Time.get_ticks_usec()
		_bm.call("enter_play")
		print(
			(
				"B2 CHECK spielen: far=%s mode=%s szene_gleich=%s"
				% [
					_bm.get("visuals").get("stage").get("far"),
					_bm.get("mode"),
					current_scene == _scene0
				]
			)
		)
		print(
			(
				"B2 UMSCHALT bauen->spielen %.1f ms (Aufruf) "
				% (float(Time.get_ticks_usec() - t) / 1000.0)
			)
		)
		_label = "fahr-nachher"
		var car: Node3D = current_scene.get_node("DriveController").get("car")
		print(
			(
				"B2 AUTO x=%.2f z=%.2f yaw=%.4f"
				% [car.position.x, car.position.z, car.get("physics").get("yaw")]
			)
		)
	elif _job == HEIGHTS.size() + 1:
		var t := Time.get_ticks_usec()
		_bm.call("enter_build")
		print(
			(
				"B2 UMSCHALT spielen->bauen %.1f ms (Aufruf)"
				% (float(Time.get_ticks_usec() - t) / 1000.0)
			)
		)
		_label = "bauen-zurueck"
	else:
		return true
	return false


func _info(kind: int) -> int:
	return int(
		RenderingServer.viewport_get_render_info(
			_sv.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, kind
		)
	)


func _report() -> void:
	var ms := float(Time.get_ticks_usec() - _t0) / 1000.0 / float(SAMPLE)
	var dc := _info(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var pr := _info(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	print(
		(
			"B2 MESSUNG %s drawcalls=%d primitive=%d frame=%.2f ms fps=%.1f"
			% [_label, dc, pr, ms, 1000.0 / ms]
		)
	)
	root.get_texture().get_image().save_png("%sb2_%s.png" % [SHOT_DIR, _label])


## Für "base": Auto an dieselbe Stelle wie im Bau-Modus (Argumente: base x z yaw).
func _place_car_like_build() -> void:
	var i := _args.find("base")
	if _args.size() < i + 4:
		return
	var at := Vector2(float(_args[i + 1]), float(_args[i + 2]))
	var city: Node = current_scene.find_child("CityLife", true, false)
	var best: Node3D = null
	var best_d := INF
	for v: Node3D in city.get("vehicles").get("vehicles"):
		var d := Vector2(v.position.x, v.position.z).distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = v
	var drive: Node = current_scene.get_node("DriveController")
	drive.call("start", best)
	drive.get("car").call("place", at, float(_args[i + 3]))
