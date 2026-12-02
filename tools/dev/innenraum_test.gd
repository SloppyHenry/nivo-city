extends Node
## Testszene Innenräume (GI.6). Begehen mit einfacher Figur, ohne Stadt.
## Fenster:  godot --path . res://tools/dev/innenraum_test.tscn
## Messlauf: godot --path . res://tools/dev/innenraum_test.tscn -- --mess
## Tasten: WASD gehen, Q/E drehen, Leertaste springen, Tab nächstes Gebäude,
## Bild hoch/runter Etage (am Aufzug: Stockwerkswahl), F12 Bildschirmfoto.
## Messung je Halt: Aufbauzeit, Dreiecke, Lichter, Bildrate (Mittel über 2 s).

const SHOT_DIR := "user://innenraum/"
## Halte des Messlaufs: Modell, Etage, Tür.
const STOPS: Array[Array] = [
	["innen/gastro/pommesbude", 0],
	["innen/justiz/polizeiwache", 0],
	["hochhaeuser/mt_wohn", 0],
	["hochhaeuser/mt_wohn", 5],
	["hochhaeuser/mt_wohn", 20],
	["innen/wohnen/einzimmer", 0],
]
const MEASURE_S := 2.0

var _catalog := InteriorCatalog.load_file()
var _room: InteriorRoom = null
var _walker: InnenraumWalker = null
var _hud: Label = null
var _stop := 0
var _measure := false
var _results: Array[String] = []

@onready var _scene3d: Node3D = $PixelViewport/SubViewport/Scene3D


func _ready() -> void:
	_measure = OS.get_cmdline_user_args().has("--mess")
	_hud = Label.new()
	_hud.position = Vector2(8, 8)
	add_child(_hud)
	_walker = InnenraumWalker.new()
	_scene3d.add_child(_walker)
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	_enter(_stop)
	if _measure:
		_run_measure.call_deferred()


func _enter(index: int) -> void:
	var stop: Array = STOPS[index % STOPS.size()]
	var key: String = stop[0]
	if _room == null or _room.key != key:
		if _room != null:
			_room.queue_free()
		var t0 := Time.get_ticks_usec()
		_room = InteriorRoom.new()
		_room.setup(key, _catalog.entry(key))
		_scene3d.add_child(_room)
		print("Laden %s: %.1f ms" % [key, (Time.get_ticks_usec() - t0) / 1000.0])
	_room.build_floor(int(stop[1]))
	_place_at(_room.arrival() if _room.current_floor == 0 else _floor_start())


## Ankunft oben: in der ersten Aufzugskabine, sonst an der Türlage der Etage.
func _floor_start() -> Vector3:
	if _room.lift_count() > 0:
		return _room.lift_point(0)
	return _room.arrival()


func _place_at(p: Vector3) -> void:
	_walker.velocity = Vector3.ZERO
	_walker.position = p
	_walker.rotation.y = PI  # Eingänge liegen vorn (−Z): Blick ins Haus


func _change_floor(step: int) -> void:
	var lift := _room.lift_at(_walker.position)
	var target := clampi(_room.current_floor + step, 0, _room.floors - 1)
	if target == _room.current_floor:
		return
	_room.build_floor(target)
	_place_at(_room.lift_point(lift) if lift >= 0 else _floor_start())


func _process(_delta: float) -> void:
	if _room == null:
		return
	var s := _room.stats
	_hud.text = (
		"%s  Etage %d/%d  %d Dreiecke  %d Lichter  Aufbau %.1f ms  %d fps%s"
		% [
			_room.key,
			_room.current_floor,
			_room.floors,
			int(s.get("dreiecke", 0)),
			int(s.get("lichter", 0)),
			float(s.get("ms", 0.0)),
			Engine.get_frames_per_second(),
			"  [Aufzug]" if _room.lift_at(_walker.position) >= 0 else "",
		]
	)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_TAB:
			_stop += 1
			_enter(_stop)
		KEY_PAGEUP:
			_change_floor(1)
		KEY_PAGEDOWN:
			_change_floor(-1)
		KEY_F12:
			_shot("handfoto_%d" % Time.get_ticks_msec())


func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(SHOT_DIR + name + ".png")
	print("Bild: ", ProjectSettings.globalize_path(SHOT_DIR + name + ".png"))


## Jeder Halt: bauen, 0,5 s gehen lassen, 2 s Bildrate messen, Foto.
func _run_measure() -> void:
	for i: int in STOPS.size():
		_enter(i)
		_walker.auto_walk = Vector2(0, -1)
		await get_tree().create_timer(0.5).timeout
		_walker.auto_walk = Vector2.ZERO
		var frames := Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		await get_tree().create_timer(MEASURE_S).timeout
		var fps := (Engine.get_process_frames() - frames) / ((Time.get_ticks_usec() - t0) / 1e6)
		var s := _room.stats
		var stop: Array = STOPS[i]
		var label := "%s_e%d" % [String(stop[0]).get_file(), int(stop[1])]
		_shot(label)
		_results.append(
			(
				"%s | %d | %d | %.1f ms | %.0f fps | Figur y %.2f"
				% [
					label,
					int(s["dreiecke"]),
					int(s["lichter"]),
					float(s["ms"]),
					fps,
					_walker.position.y
				]
			)
		)
	print("MESSUNG Innenräume (Halt | Dreiecke | Lichter | Aufbau | fps | Figur y)")
	for r: String in _results:
		print("  ", r)
	get_tree().quit()
