extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]arena_probe.gd[/code].

const OUT := "res://.tmp/shots/arena/"
## Seconds of the clock that are 22:00, 20:30 and noon (a day starts at 21:00, 1 h = 60 s).
const CONCERT := 60.0
const SUPPORT := 1410.0
const NOON := 900.0
const LIFT := 0.05
## Pictures: name, eye and goal in the hall's space.
const VIEWS := {
	"vorplatz": [Vector3(30, 5, -118), Vector3(0, 14, -40)],
	"fern": [Vector3(150, 40, -330), Vector3(0, 12, 0)],
	"foyer": [Vector3(-26, 3, -57), Vector3(20, 4, -58)],
	"saal_hinten": [Vector3(9, 2.2, -15), Vector3(0, 7, 30)],
	"rang": [Vector3(-27, 9, -20), Vector3(4, 3, 24)],
	"buehne": [Vector3(3, 3.6, 24), Vector3(-2, 6, -20)],
	"menge": [Vector3(10, 1.7, 8), Vector3(4, 2, -4)],
}
## The way of a player from the forecourt through a tunnel to the floor (x, z).
const WAY: Array[Vector2] = [
	Vector2(0, -78), Vector2(0, -62), Vector2(6, -50), Vector2(6, -30), Vector2(6, -14)
]

var _hall: ArenaHall


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not await _boot():
		print("ARENA ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_place()
	await _wait(1.0)
	while not _hall.is_built():
		await _wait(0.2)
	_cam.fov = 70.0
	_cam.far = 2000.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_hall.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	await _pictures()
	await _walk_in()
	print("ARENA ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## The arena of the map, or one more beside the city, just above the ground there.
func _place() -> void:
	var world := get_tree().current_scene
	var interiors := world.get_node("InteriorGame") as InteriorGame
	if not interiors.halls.is_empty():
		_hall = interiors.halls[0]
		return
	var life := world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife
	var spot := _level_spot(life)
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	map.props.append({"typ": Arena.PROP, "x": spot.x, "z": spot.z, "rot": 0.0})
	ArenaSetup.attach(world, _use.client, interiors)
	map.props.pop_back()
	_hall = interiors.halls[0]
	_hall.position.y = spot.y + LIFT
	print("ARENA bei %s" % _hall.position)


## Middle of the lot with the least slope; y is the highest ground on it.
func _level_spot(life: CityLife) -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for i: int in 41 * 41:
		var at := Vector2(i % 41 - 20, i / 41 - 20) * 60.0
		var lot := Rect2(Arena.LOT.position + at, Arena.LOT.size)
		if life.lots.any(func(r: Rect2) -> bool: return r.intersects(lot)):
			continue
		var low := INF
		var high := -INF
		for k: int in 25:
			var p := lot.position + lot.size * Vector2(k % 5, k / 5) / 4.0
			var y := life.road.ground_at(p.x, p.y)
			low = minf(low, y)
			high = maxf(high, y)
		if high - low < least:
			least = high - low
			best = Vector3(at.x, high, at.y)
	return best


func _pictures() -> void:
	for label: String in VIEWS:
		_time(CONCERT)
		_view(label)
		await _wait(5.0)
		await _save(label)
		await _times(label)
	_time(SUPPORT)
	_view("saal_hinten")
	await _wait(5.0)
	await _save("vorband")
	_time(NOON)
	_view("vorplatz")
	await _wait(5.0)
	await _save("mittag")


func _view(label: String) -> void:
	var v: Array = VIEWS[label]
	_put_down(Vector3(v[0].x, 0.0, v[0].z))
	_look(_hall.to_global(v[0]), _hall.to_global(v[1]))


func _time(seconds: float) -> void:
	_host.server_core().clock.seconds = seconds


## Frame time with hall and audience, without the audience, and without the hall.
func _times(label: String) -> void:
	var show := _hall.get_node("Programm") as ArenaShow
	var people := show.audience.counts()
	var full := await _frame_ms()
	show.set_process(false)
	show.audience.visible = false
	var empty := await _frame_ms()
	show.set_process(true)
	_hall.visible = false
	var none := await _frame_ms()
	_hall.visible = true
	print(
		(
			"  BILDZEIT %-12s %.1f ms, ohne Publikum %.1f, ohne Halle %.1f, Leute %d + %d"
			% [label, full, empty, none, people.x, people.y]
		)
	)


func _walk_in() -> void:
	_time(CONCERT)
	_modes.avatar.camera.make_current()
	_put_down(Vector3(WAY[0].x, 0.0, WAY[0].y))
	await _wait(0.5)
	for p: Vector2 in WAY.slice(1):
		await _walk_to(_hall.to_global(Vector3(p.x, 0.0, p.y)))
	var at := _hall.to_local(_modes.avatar.global_position)
	var goal := WAY[-1]
	_check(Vector2(at.x, at.z).distance_to(goal) < 0.5, "im Innenraum, bei %s" % at)
	_check(absf(at.y) < 0.1, "Füße auf %.2f m" % at.y)
	await _save("spieler_innenraum")
	await _walk_to(_hall.to_global(Vector3(16.5, 0.0, 0.0)))
	await _walk_to(_hall.to_global(Vector3(30.0, 0.0, 0.0)))
	at = _hall.to_local(_modes.avatar.global_position)
	_check(at.x < 18.2, "Brüstung hält, bei %s" % at)


func _put_down(at: Vector3) -> void:
	var p := _hall.to_global(at)
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), _hall.rotation.y)
	_modes.avatar.position.y = p.y


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OUT + label + ".png")
