class_name RoadEditor
extends RefCounted
## Straßenbau auf den Kartendaten: führt eine Änderung aus, merkt sie im [BuildHistory],
## baut den betroffenen Teil des Netzes neu ([RoadRebuild]) und meldet die Kacheln.
## Quelle der Wahrheit bleibt [MapData]; der Straßenplan wird daraus neu gelesen.
##
## Zwei Stufen: 1. sofort sichtbar (neue Straße als [RoadProvisional], sonst die Zellen
## entlang der Linie exakt), 2. im Hintergrund der volle Neubau samt Kreuzungsumfeld,
## der beim nächsten [method process] eingesetzt wird.

## Das Netz wurde neu gebaut: berührte Kacheln und geänderte Linien (xz).
signal rebuilt(tiles: Array, lines: Array)

var map: MapData
var history: BuildHistory
var store: RoadStore
var provisional: RoadProvisional
var ground := GroundHeight.new()
var plan: StreetPlanData
var rebuild := RoadRebuild.new()
## Zahl der Änderungen seit dem Laden (Spurnetz muss beim Spielen neu gebaut werden).
var edits := 0
## Zeit der letzten Änderung bis zum sichtbaren Ergebnis in ms (Stufe 1).
var last_ms := 0.0
## Zeit bis zum endgültigen Mesh in ms (Stufe 2, nach [method process]).
var final_ms := 0.0

var _job: RoadRebuild.Job
var _job_lines: Array = []
var _t_click := 0


func setup(m: MapData, h: BuildHistory, s: RoadStore, prov: RoadProvisional = null) -> void:
	map = m
	history = h
	store = s
	provisional = prov
	plan = MapPlan.to_plan(map, ground)


## Führt [op] (ändert [map], liefert {"lines": [...]} oder leer) mit Verlaufseintrag aus.
func apply(label: String, op: Callable) -> Dictionary:
	var before := MapState.capture(map)
	var res: Dictionary = op.call()
	if res.is_empty():
		MapState.restore(map, before)
		return {}
	history.record(label, before, MapState.capture(map))
	edits += 1
	refresh(res["lines"], res.get("spots", []), res.get("add", []), res.get("erase", []))
	return res


## Setzt [state] ein (Rückgängig/Wiederholen) und baut den Unterschied neu.
func restore(state: Dictionary) -> void:
	if state.is_empty():
		return
	var current := MapState.capture(map)
	MapState.restore(map, state)
	edits += 1
	refresh(RoadDiff.lines(current, state), [], [])


## Stufe 1 und Start von Stufe 2 für die geänderten [lines].
func refresh(lines: Array, spots: Array = [], added: Array = [], erased: Array = []) -> void:
	_t_click = Time.get_ticks_usec()
	process(true)
	plan = MapPlan.to_plan(map, ground)
	var all := RoadRebuild.dirty_cells(lines, spots)
	var fast := provisional != null and not (added.is_empty() and erased.is_empty())
	if fast:
		_quick_visual(added, erased)
	else:
		var quick := RoadRebuild.dirty_cells(lines, [], true)
		var touched := rebuild.run(store, plan, ground, quick)
		rebuilt.emit(touched, lines)
		for c: Vector2i in quick:
			all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_job = rebuild.start(plan, ground, all)
	_job_lines = lines


## Jeden Frame aufrufen: setzt einen fertigen Hintergrund-Neubau ein ([force]: wartet darauf).
func process(force: bool = false) -> void:
	if _job == null or not (force or _job.is_done()):
		return
	var touched := rebuild.finish(store, _job)
	_job = null
	if provisional != null:
		provisional.clear()
	final_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	rebuilt.emit(touched, _job_lines)


## Beenden: laufenden Hintergrund-Neubau abwarten, ohne ihn einzusetzen.
func shutdown() -> void:
	rebuild.abandon(_job)
	_job = null


func is_busy() -> bool:
	return _job != null


## Stufe 1 ohne Neubau: alte Flächen ausschneiden, neue Linien als Sofortbild zeigen.
func _quick_visual(added: Array, erased: Array) -> void:
	if not erased.is_empty():
		var polys: Array = []
		for d: Dictionary in erased:
			polys.append_array(RoadStore.footprint(d["line"], d["cls"]))
		if not polys.is_empty():
			store.erase_footprints(polys)
	if not added.is_empty():
		provisional.show_polys(added, store.materials, ground)
