class_name ServerProfil
extends RefCounted
## Grobe Zeitmessung je Teilsystem des Servers, nur mit Umgebungsvariable NIVO_PROFIL=1:
## meldet alle [constant EVERY] s, wie viel ms je Sekunde jedes Teilsystem und der ganze
## Frame ([code]Performance.TIME_PROCESS[/code]) brauchen.

const EVERY := 10.0

static var on := OS.get_environment("NIVO_PROFIL") == "1"
static var _sum: Dictionary[String, int] = {}
static var _open: Dictionary[String, int] = {}
static var _time := 0.0
static var _frames := 0
static var _process_ms := 0.0
static var _dumped := false


static func begin(part: String) -> void:
	if on:
		_open[part] = Time.get_ticks_usec()


static func end(part: String) -> void:
	if on and _open.has(part):
		_sum[part] = _sum.get(part, 0) + Time.get_ticks_usec() - _open[part]


## Einmal je Frame (Spielhost); gibt alle [constant EVERY] s aus.
static func frame(delta: float) -> void:
	if not on:
		return
	_time += delta
	_frames += 1
	_process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	if _time < EVERY:
		return
	var parts: PackedStringArray = []
	for k: String in _sum:
		parts.append("%s=%.1f" % [k, _sum[k] / 1000.0 / _time])
	print(
		(
			"PROFIL fps=%.1f frame=%.1f ms/s %s"
			% [_frames / _time, _process_ms / _time, " ".join(parts)]
		)
	)
	if _sum.has("autos") and not _dumped:
		_dumped = true
		_dump_processing()
	_sum.clear()
	_time = 0.0
	_frames = 0
	_process_ms = 0.0


## Einmal: welche Knoten je Skript/Klasse rechnen jeden Frame mit.
static func _dump_processing() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var count: Dictionary[String, int] = {}
	for n: Node in root.find_children("*", "", true, false):
		if not n.can_process():
			continue
		if not (n.is_processing() or n.is_physics_processing()):
			continue
		var scr := n.get_script() as Script
		var key := n.get_class() if scr == null else scr.resource_path.get_file()
		if n.is_physics_processing():
			key += "(physik)"
		count[key] = count.get(key, 0) + 1
	print("PROFIL Knoten: %s" % count)
