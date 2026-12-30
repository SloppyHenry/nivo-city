extends SceneTree
## Checks on foot that every room of an authored house can be reached from its doors, empty
## and with its furniture list ([HouseFurniture]).
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/raum_probe.gd <key,key…>

const HOUSE := preload("res://tools/dev/innenraum/bewegung_haus.gd")
## Feet this far above or below the floor of a room still stand in it (m).
const LEVEL := 0.6
const WAIT_MS := 120000
## A room missed on the coarse grid is tried again from this far around it, on a finer one (m).
const AROUND := 4.0
const FINE := 0.1
## Most places looked at in one house: an airport terminal has many.
const CELLS := 400000

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	for key: String in OS.get_cmdline_user_args()[-1].split(","):
		for furnished: bool in [false, true]:
			await _check(key, furnished)
	print("RAUM ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	quit(mini(_bad, 1))


func _check(key: String, furnished: bool) -> void:
	var house := HOUSE.new()
	house.bare = true  # the list is put up below
	if not await house.build(self, key):
		print("RAUM %s: kein freier Platz hinter der Tür" % key)
		_bad += 1
		return
	var put := 0
	if furnished:
		put = await _furnish(house)
		house.starts.clear()
		for d: Dictionary in house.model.entry["tueren"]:
			house._add_start(d["pos"], -(d["richtung"] as Vector3))
	var doors := (house.model.entry["tueren"] as Array).size()
	if house.starts.size() < doors:
		print("RAUM %s: %d von %d Türen frei" % [key, house.starts.size(), doors])
		_bad += 1
	var cells: Array = house.flood(null, CELLS).cells.values()
	var missing := PackedStringArray()
	var rooms := house.model.rooms()
	if house.model.floors > 1:  # the lift leads to the others, only the ground floor stands
		rooms = rooms.filter(func(r: Dictionary) -> bool: return int(r["etage"]) == 0)
	for r: Dictionary in rooms:
		if not cells.any(_stands_in.bind(r)) and not _closely(house, cells, r):
			missing.append("%s (%d)" % [r.get("name", r["typ"]), int(r["etage"])])
	_bad += missing.size()
	var text := "RAUM %s | %s | Möbelgruppen %d | Zellen %d | Räume %d, nicht erreicht: %s"
	var what := "eingerichtet" if furnished else "leer"
	print(text % [key, what, put, cells.size(), rooms.size(), ", ".join(missing)])
	house.drop()
	await process_frame


## Whether room [param r] is reached on a finer grid from the [param cells] around it.
func _closely(house: HOUSE, cells: Array, r: Dictionary) -> bool:
	var x: Array = r["x"]
	var y: Array = r["y"]
	var from := Vector3(float(x[0]), float(r["boden_z"]) - LEVEL, -float(y[1]))
	var size := Vector3(float(x[1]) - float(x[0]), LEVEL * 2.0, float(y[1]) - float(y[0]))
	var near := AABB(from, size).grow(AROUND)
	var starts: Array[Vector3] = []
	starts.assign(cells.filter(near.has_point))
	var fine := HOUSE.FLOOD.new(FINE)
	fine.limit = CELLS  # ground outside the house counts too
	fine.fill(house.space, starts, near.has_point)
	return fine.cells.values().any(_stands_in.bind(r))


## Hangs the whole list and waits until every group stands.
func _furnish(house: HOUSE) -> int:
	var node := HouseFurniture.hang(house.model.pieces, house.node)
	var end := Time.get_ticks_msec() + WAIT_MS
	while node.waiting() > 0 and Time.get_ticks_msec() < end:
		await process_frame
	if node.waiting() > 0:
		print("RAUM %s: %d Möbelgruppen fehlen" % [house.key, node.waiting()])
		_bad += 1
	await physics_frame
	await physics_frame
	return node.hung


static func _stands_in(p: Vector3, r: Dictionary) -> bool:
	var x: Array = r["x"]
	var y: Array = r["y"]
	if absf(p.y - float(r["boden_z"])) > LEVEL:
		return false
	return p.x > float(x[0]) and p.x < float(x[1]) and -p.z > float(y[0]) and -p.z < float(y[1])
