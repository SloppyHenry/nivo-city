extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]arena_probe.gd[/code].

const OUT := "res://.tmp/shots/arena/"
## Seconds of the clock that are 22:00, 20:30 and noon (a day starts at 21:00, 1 h = 60 s).
const CONCERT := 60.0
const SUPPORT := 1410.0
const NOON := 900.0
## 19:36, the hall fills.
const DOORS := 1356.0
## What is left out in turns when measuring, how often, frames to settle and frames measured.
const PARTS: Array[String] = ["ohne Menge", "ohne Figuren", "ohne Publikum"]
const FITTINGS: Array[String] = ["ohne Sitze", "ohne Möbel"]
## Lamps of [ArenaLight] by the view that shows them, left out one by one and all together.
const LAMPS := {"saal_hinten": "hall", "rang": "hall", "foyer": "foyer"}
const ROUNDS := 25
const SETTLE := 6
const PER_ROUND := 20
## Where the arena is tried out while the map has none.
const SPOT := {"typ": Arena.PROP, "x": 551.5, "z": -264.0, "rot": 90.0}
## Views whose frame time is measured.
const TIMED: Array[String] = ["foyer", "saal_hinten", "rang", "buehne", "menge"]
## Pictures: name, eye and goal in the hall's space.
const VIEWS := {
	"vorplatz": [Vector3(18, 7, -104), Vector3(0, 14, -40)],
	"fern": [Vector3(150, 40, -330), Vector3(0, 12, 0)],
	"foyer": [Vector3(-26, 3, -57), Vector3(20, 4, -58)],
	"saal_hinten": [Vector3(9, 2.2, -15), Vector3(0, 7, 30)],
	"rang": [Vector3(-30, 14, -30), Vector3(4, 3, 24)],
	"buehne": [Vector3(3, 3.6, 24), Vector3(-2, 6, -20)],
	# Where two blocks of [ArenaSeats] meet, as far from their middles as it gets.
	"block_rand": [Vector3(4.0, 12.4, -31.5), Vector3(-1.5, 11.0, -34.7)],
	"umgang": [Vector3(-43, 2.4, -20), Vector3(-43, 2, 10)],
	"lieferhof": [Vector3(24, 5, 84), Vector3(-4, 3, 55)],
	"menge": [Vector3(10, 3.4, 14), Vector3(5, 1, 0)],
}
## The way of a player from the forecourt through a tunnel to the floor (x, z).
const WAY: Array[Vector2] = [
	Vector2(0, -78), Vector2(0, -62), Vector2(6, -50), Vector2(6, -30), Vector2(6, -14)
]

## Started like the main menu: with the terrain of the map.
var menu := false
var _hall: ArenaHall
## Lamps left out one by one in this view.
var _lamps: Array[OmniLight3D] = []


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if menu:
		await _enter_play()
	# A busy computer needs several goes to load the city.
	if not (await _boot() or await _boot() or await _boot()):
		print("ARENA ERGEBNIS FEHLER: Welt nicht bereit")
		return
	var world := get_tree().current_scene
	_hall = (world.get_node("InteriorGame") as InteriorGame).halls[0]
	_ground(world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife)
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
	await _sit()
	print("ARENA ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## Puts an arena at [constant SPOT] on the loaded map (only in memory) if it has none.
func add_to_map() -> void:
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	if not map.props.any(func(p: Dictionary) -> bool: return str(p["typ"]) == Arena.PROP):
		map.props.append(SPOT)


## The main menu's world starts in the editor and changes to play once its streets stand.
func _enter_play() -> void:
	var build: BuildMode = null
	while build == null or not build.roads.store.is_ready():
		await get_tree().process_frame
		var world := get_tree().current_scene
		build = world.get_node_or_null("BuildMode") as BuildMode if world != null else null
	await _wait(3.0)
	build.enter_play()


## Ground under the lot against the floor of the hall: it must lie below everywhere.
func _ground(life: CityLife) -> void:
	var ground := Arena.heights(_hall.transform, life.road.ground_at)
	print("ARENA bei %s, Boden %.2f bis %.2f m" % [_hall.position, ground.x, ground.y])
	_check(ground.y < _hall.position.y, "Boden unter dem Hallenboden")


func _pictures() -> void:
	for label: String in VIEWS:
		_time(CONCERT)
		_view(label)
		await _wait(5.0)
		await _save(label)
		if label in TIMED and not menu and not OS.get_cmdline_user_args().has("bilder"):
			await _times(label)
	_time(SUPPORT)
	_view("saal_hinten")
	await _wait(5.0)
	await _save("vorband")
	_time(DOORS)
	for label: String in ["saal_hinten", "menge", "rang"]:
		_view(label)
		await _wait(8.0)
		await _save("einlass_" + label)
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


## Frame time of the hall in turns with everything and without a part. What a part costs is the
## median of the differences within the rounds: other work on the computer hits both sides alike.
func _times(label: String) -> void:
	var show := _hall.get_node("Programm") as ArenaShow
	var people := show.audience.counts()
	var all_ms: Array[float] = []
	var parts := _parts(label)
	var cost := {}
	for round_no: int in ROUNDS:
		var whole := await _round(show, "alles")
		all_ms.append(whole.x)
		for part: String in parts:
			var less := await _round(show, part)
			# Once more with everything: the mean of before and after takes out a drift.
			var after := await _round(show, "alles")
			var diff := (whole + after) / 2.0 - less
			cost[part] = cost.get(part, []) + [diff]
			whole = after
	print(
		(
			"  BILDZEIT %-12s Leute %d + %d, Bild %.1f ms, Last %s"
			% [label, people.x, people.y, _middle(all_ms, 0.5), _load()]
		)
	)
	for part: String in parts:
		var ms: Array = cost[part].map(func(v: Vector2) -> float: return v.x)
		var gpu: Array = cost[part].map(func(v: Vector2) -> float: return v.y)
		print(
			(
				"    %-14s kostet %.2f ms (Hälfte der Runden %.2f bis %.2f), Grafik %.2f ms"
				% [part, _middle(ms, 0.5), _middle(ms, 0.25), _middle(ms, 0.75), _middle(gpu, 0.5)]
			)
		)


## What is left out in the view [param label].
func _parts(label: String) -> Array[String]:
	var out: Array[String] = PARTS + FITTINGS
	_lamps = []
	if LAMPS.has(label):
		_lamps = _hall.light.get(LAMPS[label])
		out.append("ohne Lampen")
	for i: int in _lamps.size():
		out.append("ohne Lampe %d" % (i + 1))
	return out


## Medians of one round with [param part]: frame and graphics time (ms).
func _round(show: ArenaShow, part: String) -> Vector2:
	var view := (_hall.get_viewport() as SubViewport).get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	_leave_out(show, part)
	_switch_lamps(part)
	for k: int in SETTLE:
		await get_tree().process_frame
	var ms := []
	var gpu := []
	for k: int in PER_ROUND:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		ms.append(float(Time.get_ticks_usec() - t) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	return Vector2(_middle(ms, 0.5), _middle(gpu, 0.5))


## Load of the computer over the last minute (Linux).
static func _load() -> String:
	var f := FileAccess.open("/proc/loadavg", FileAccess.READ)
	return "unbekannt" if f == null else f.get_line().get_slice(" ", 0)


## Switches the lamps [param part] names off and all others of the plain light on.
func _switch_lamps(part: String) -> void:
	for lamp: Light3D in _hall.light.hall + _hall.light.foyer:
		lamp.visible = part != "ohne Lampen"
	for i: int in _lamps.size():
		if part == "ohne Lampe %d" % (i + 1):
			_lamps[i].visible = false


func _leave_out(show: ArenaShow, part: String) -> void:
	var audience := show.audience
	var all := part not in PARTS
	_hall.get_node("Sitze").visible = part != "ohne Sitze"
	_hall.get_node("Einrichtung").visible = part != "ohne Möbel"
	audience.get_node("Menge").visible = all or part == "ohne Figuren"
	for n: Node in audience.get_children():
		if n is NightFigure:
			var on := all or part == "ohne Menge"
			(n as Node3D).visible = on
			n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	show.set_process(all)


static func _middle(list: Array, share: float) -> float:
	var sorted := list.duplicate()
	sorted.sort()
	return float(sorted[int((sorted.size() - 1) * share)])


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
	await _wait(3.0)
	await _save("spieler_innenraum")
	await _walk_to(_hall.to_global(Vector3(16.5, 0.0, 0.0)))
	await _walk_to(_hall.to_global(Vector3(30.0, 0.0, 0.0)))
	at = _hall.to_local(_modes.avatar.global_position)
	_check(at.x < 18.2, "Brüstung hält, bei %s" % at)


## Sits down on a seat of the stands and gets up again.
func _sit() -> void:
	var house := _use.venues.venue(InteriorGame.site_id(Arena.MODEL, _hall.transform))
	_check(house != null, "Plätze der Halle bekannt")
	if house == null:
		return
	var from := Vector3(-24.0, 4.0, -4.0)
	var best := 0
	for i: int in house.stands.size():
		var gap := (house.stands[i]["pos"] as Vector3).distance_to(from)
		if gap < (house.stands[best]["pos"] as Vector3).distance_to(from):
			best = i
	var seat: Vector3 = house.stands[best]["pos"]
	_put_down(Vector3(seat.x, seat.y, seat.z))
	await _wait(1.0)
	_use.client.request(
		func(id: int, me: String) -> Dictionary: return NightMessage.use(id, me, house.id, best)
	)
	await _wait(2.0)
	_check(_use.is_seated(), "sitzt auf Platz %d bei %s" % [best, seat])
	await _save("spieler_sitzt")
	_use.escape_close()
	await _wait(1.0)
	var at := _hall.to_local(_modes.avatar.global_position)
	_check(not _use.is_seated() and at.distance_to(seat) < 2.0, "steht wieder auf, bei %s" % at)


func _put_down(at: Vector3) -> void:
	var p := _hall.to_global(at)
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), _hall.rotation.y)
	_modes.avatar.position.y = p.y


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(
		OUT + ("menue_" if menu else "") + label + ".png"
	)
