extends SceneTree
## Hitch-Treiber (T0.1/T0.2, docs/AUFTRAG_TEMPO.en.md Abschnitt 3): spielt eine
## feste Route ab (Kamera-Position über die verstrichene Wanduhr-Zeit, nicht über
## die Frame-Anzahl) und zeichnet jede Frame-Zeit mit Time.get_ticks_usec() auf.
## Pro Route eine Zeile HITCH route=… frames=… avg=… p50=… p95=… p99=… max=…
## over25=… over50=… vsync16=…% (ms, 2 Stellen) und die Roh-Frames als CSV nach
## .gyro_tmp/hitch/<route>_<n>.csv (eine Zeile je Frame: <frame>,<usec>).
##
## Argumente (Stil wie perf_driver.gd): "raw" (VSync aus), "off:<name>",
## "hide:<name>", "noshadow", "nopost", "stage:<n>", dazu "route:<name>" (mehrfach,
## Default "still"), "all" (alle Routen einmal), "run:<n>" (CSV-Nummerierung),
## "sec:<s>" (Route kürzen – nur Smoke-Test).

const HitchStats := preload("res://tools/dev/hitch_stats.gd")

## Verzeichnis der Roh-CSVs.
const CSV_DIR := ".gyro_tmp/hitch/"
## Frames nach dem Szenenwechsel, bevor die Aufnahme startet (Welt aufbauen lassen).
const WARMUP_FRAMES := 60
## Route -> Dauer in Sekunden; T0.2 füllt die bewegten Routen.
const ROUTE_SECONDS := {"still": 30.0}
## Pose der Route "still": Startwerte der DebugCamera (target, yaw, pitch, distance).
const STILL_POSE := [Vector3(0.0, 3.0, 0.0), 0.679, 0.688, 86.6]

## Argument off:<name> -> Knotenname im Baum (wie perf_driver.gd).
const OFF_NODES: Dictionary = {
	"citizens": "Citizens",
	"vehicles": "Vehicles",
	"lamps": "StreetLamps",
	"lights": "LightBudget",
	"traffic": "TrafficLightController",
	"signals": "TrafficLights",
	"furniture": "StreetFurniture",
	"trees": "Trees",
	"plants": "Plants",
	"zones": "ZoneStreamer",
}

## Nachverarbeitungs-Flags für "nopost" (wie perf_driver.gd).
const POST_FLAGS: Array[StringName] = [
	&"glow_enabled",
	&"ssao_enabled",
	&"ssr_enabled",
	&"volumetric_fog_enabled",
	&"fog_enabled",
]

var _frames: int = 0
var _raw: bool = false
var _off: PackedStringArray = []
var _no_shadow: bool = false
var _no_post: bool = false
var _stage: int = -1
var _routes: PackedStringArray = []
var _run_base: int = 0
var _sec_override: float = -1.0
var _route_i: int = 0
var _route_start_usec: int = 0
var _last_tick: int = 0
var _stats: RefCounted = null
var _csv_rows: PackedStringArray = []
## DebugCamera als Node (dynamisch: Autoload-Typen kompilieren im -s-Modus nicht).
var _cam: Node = null


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg == "raw":
			_raw = true
		elif arg == "all":
			for route: String in ROUTE_SECONDS.keys():
				_routes.append(route)
		elif arg.begins_with("route:"):
			_routes.append(arg.trim_prefix("route:"))
		elif arg.begins_with("run:"):
			_run_base = int(arg.trim_prefix("run:"))
		elif arg.begins_with("sec:"):
			_sec_override = float(arg.trim_prefix("sec:"))
		elif arg.begins_with("off:"):
			_off.append(arg.trim_prefix("off:"))
		elif arg.begins_with("hide:"):
			_off.append("hide_" + arg.trim_prefix("hide:"))
		elif arg == "noshadow":
			_no_shadow = true
		elif arg == "nopost":
			_no_post = true
		elif arg.begins_with("stage:"):
			_stage = clampi(int(arg.trim_prefix("stage:")), 0, 2)
	if _routes.is_empty():
		_routes.append("still")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and _raw:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == WARMUP_FRAMES:
		_setup_world()
	if _frames < WARMUP_FRAMES:
		return false
	return _tick_route()


## Wendet off/hide/noshadow/nopost/stage an und holt die Kamera.
func _setup_world() -> void:
	_disable_systems()
	_disable_shadows()
	_disable_post()
	if _stage >= 0:
		var settings: Node = root.get_node("Settings")
		var data: Object = settings.get("data")
		data.get("graphics").set("view_distance", _stage)
		print("STAGE ", _stage)
	_cam = current_scene.find_child("Camera3D", true, false)


## Ein Frame der laufenden Route: Frame-Zeit aufnehmen, Pose setzen, Ende prüfen.
func _tick_route() -> bool:
	var now := Time.get_ticks_usec()
	if _stats == null:
		_start_route(now)
	if _last_tick > 0:
		var usec := now - _last_tick
		_stats.call("add", usec)
		_csv_rows.append("%d,%d" % [_stats.call("count") - 1, usec])
	_last_tick = now
	var elapsed := (now - _route_start_usec) / 1000000.0
	var route: String = _routes[_route_i]
	_apply_pose(route, elapsed)
	if elapsed >= _route_seconds(route):
		_finish_route()
		_route_i += 1
		if _route_i >= _routes.size():
			return true
	return false


## Startet die nächste Route: Aufnahme zurücksetzen, Startzeit merken.
func _start_route(now: int) -> void:
	_route_start_usec = now
	_last_tick = 0
	_stats = HitchStats.new()
	_csv_rows.clear()
	print("ROUTE start=%s sec=%.1f" % [_routes[_route_i], _route_seconds(_routes[_route_i])])


## Beendet die laufende Route: CSV schreiben und HITCH-Zeile ausgeben.
func _finish_route() -> void:
	var route: String = _routes[_route_i]
	_write_csv(route, _run_base + _route_i)
	_print_hitch(route)


## Dauer der Route in Sekunden; sec:-Override schlägt ROUTE_SECONDS.
func _route_seconds(route: String) -> float:
	if _sec_override >= 0.0:
		return _sec_override
	return float(ROUTE_SECONDS.get(route, 30.0))


## Setzt die Kamera auf die Pose der Route zur Zeit [t] (auch _cur_*, keine Dämpfung).
func _apply_pose(route: String, t: float) -> void:
	if _cam == null:
		return
	var pose: Array = _route_pose(route, t)
	_cam.set("target", pose[0])
	_cam.set("yaw", pose[1])
	_cam.set("pitch", pose[2])
	_cam.set("distance", pose[3])
	_cam.set("_idle", -1000.0)
	_cam.set("_cur_target", pose[0])
	_cam.set("_cur_yaw", pose[1])
	_cam.set("_cur_pitch", pose[2])
	_cam.set("_cur_distance", pose[3])


## Pose der Route [route] zur Zeit [t]: [Vector3 target, yaw, pitch, distance].
func _route_pose(route: String, _t: float) -> Array:
	match route:
		"still":
			return STILL_POSE
	push_error("Unbekannte Route: " + route)
	return STILL_POSE


## Schreibt die aufgenommenen Frames als CSV (eine Zeile je Frame: <frame>,<usec>).
func _write_csv(route: String, n: int) -> void:
	DirAccess.make_dir_recursive_absolute(CSV_DIR)
	var path := "%s%s_%d.csv" % [CSV_DIR, route, n]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("CSV nicht schreibbar: " + path)
		return
	for row: String in _csv_rows:
		file.store_line(row)
	file.close()
	print("CSV %s rows=%d" % [path, _csv_rows.size()])


## Gibt die HITCH-Zeile der laufenden Route aus (alle Zeiten in ms).
func _print_hitch(route: String) -> void:
	var frames: int = _stats.call("count")
	var avg: float = _stats.call("avg_usec") / 1000.0
	var p50: float = _stats.call("percentile_usec", 50.0) / 1000.0
	var p95: float = _stats.call("percentile_usec", 95.0) / 1000.0
	var p99: float = _stats.call("percentile_usec", 99.0) / 1000.0
	var max_ms: float = _stats.call("max_usec") / 1000.0
	var over25: int = _stats.call("over_usec", HitchStats.HITCH_USEC)
	var over50: int = _stats.call("over_usec", HitchStats.SPIKE_USEC)
	var vsync16: float = _stats.call("vsync16_share")
	print(
		(
			(
				"HITCH route=%s frames=%d avg=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f"
				+ " over25=%d over50=%d vsync16=%.1f%%"
			)
			% [route, frames, avg, p50, p95, p99, max_ms, over25, over50, vsync16]
		)
	)


## Legt die per off:<name> genannten Systeme still; hide:<name> blendet sie aus.
func _disable_systems() -> void:
	for off_name: String in _off:
		var key: String = (
			off_name.trim_prefix("hide_") if off_name.begins_with("hide_") else off_name
		)
		var node_name: String = OFF_NODES.get(key, "")
		if node_name.is_empty():
			print("OFF unbekannt: ", off_name)
			continue
		var node: Node = current_scene.find_child(node_name, true, false)
		if node == null:
			print("OFF nicht gefunden: ", off_name)
			continue
		if off_name.begins_with("hide_"):
			node.visible = false
		else:
			node.process_mode = Node.PROCESS_MODE_DISABLED
		print("OFF ", off_name)


## Schatten aus, wenn „noshadow" gesetzt ist (nur für die Messung).
func _disable_shadows() -> void:
	if not _no_shadow:
		return
	var env: Node = current_scene.find_child("NightEnvironment", true, false)
	var moon: Node = env.find_child("MoonLight", true, false)
	moon.set("shadow_enabled", false)
	print("NOSHADOW")


## Nachverarbeitung aus, wenn „nopost" gesetzt ist (nur für die Messung).
func _disable_post() -> void:
	if not _no_post:
		return
	var env: Node = current_scene.find_child("NightEnvironment", true, false)
	var post: Environment = env.get("environment")
	for flag: StringName in POST_FLAGS:
		post.set(flag, false)
	print("NOPOST")
