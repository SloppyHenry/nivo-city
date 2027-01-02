extends SceneTree
## Checks in houses with a furniture list that every room can be walked to between the
## furniture, and which places for players ([NightVenues]) are out of reach.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/moebel_wege.gd [key,key…]
## Without keys: all night life houses; `haeuser`: all houses sold whole whose rooms are open;
## `leer` as a word of its own: without the furniture.
## End: "MOEBEL WEGE ERGEBNIS ok|<n> Fehler".

const HOUSE := preload("res://tools/dev/innenraum/bewegung_haus.gd")
## A cell this close to the height of a room's floor belongs to it (m).
const LEVEL := 0.7
## A bay or niche narrower than this is part of its room, nobody has to stand in it (m).
const NICHE := 1.0
## Give up after so many cells.
const CELLS := 250000

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := Array(OS.get_cmdline_user_args()).filter(
		func(a: String) -> bool: return not a.begins_with("res://")
	)
	var bare := args.has("leer")
	args.erase("leer")
	var keys := Array(NightlifeModels.all() if args.is_empty() else str(args[0]).split(","))
	if args.has("haeuser"):
		keys = HouseDoors.open_models()
	for key: String in keys:
		var house := HOUSE.new()
		house.bare = bare
		if await house.build(self, key):
			_rooms(house)
			_places(house)
		else:
			_bad += 1
			print("HAUS ", key, " ohne freien Platz hinter der Tür")
		house.drop()
		await physics_frame
	print("MOEBEL WEGE ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	quit(0 if _bad == 0 else 1)


func _rooms(h: HOUSE) -> void:
	var flood := h.flood(null, CELLS)
	if flood.full:
		print("HAUS ", h.key, " zu groß, nicht ganz geprüft")
		_bad += 1
	var cells: Array = flood.cells.values()
	h.set_meta(&"cells", cells)
	for r: Dictionary in h.model._rooms:
		var x: Array = r["x"]
		var y: Array = r["y"]
		var area := Rect2(x[0], -float(y[1]), x[1] - x[0], y[1] - y[0])
		if bool(r.get("nische", false)) and minf(area.size.x, area.size.y) < NICHE:
			continue
		var level := float(r["boden_z"])
		var inside := cells.filter(
			func(p: Vector3) -> bool:
				return area.has_point(Vector2(p.x, p.z)) and absf(p.y - level) < LEVEL
		)
		_bad += int(inside.is_empty())
		var label := "%s Etage %d %s" % [h.key, int(r["etage"]), r["typ"]]
		print("RAUM %s %s, %d Stellen" % ["ok   " if inside else "FEHLT", label, inside.size()])


func _places(h: HOUSE) -> void:
	var cells: Array = h.get_meta(&"cells")
	var far := {}
	var count := 0
	var venues := NightVenues.new()
	venues.add(h.key, Transform3D.IDENTITY)
	if venues.list.is_empty():  # no seats and beds for players
		return
	var v := venues.list[0]
	for i: int in v.stands.size():
		var s: Dictionary = v.stands[i]
		if not (s["innen"] and s["frei"]):
			continue
		count += 1
		var at: Vector3 = s["pos"]
		var reach := NightUse.REACH + v.slack(i)
		var near := cells.any(
			func(p: Vector3) -> bool:
				return (
					Vector2(p.x - at.x, p.z - at.z).length() < reach
					and absf(p.y - at.y) < NightUse.MAX_DY
				)
		)
		if not near:
			far.get_or_add(s["art"], []).append(at.snapped(Vector3.ONE * 0.1))
			_bad += 1
	print("PLAETZE %s: %d, nicht erreichbar %s" % [h.key, count, far])
